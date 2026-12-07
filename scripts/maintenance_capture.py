#!/usr/bin/env python3
"""M1 disposable capture core. No production target/configuration interface."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import queue
import re
import selectors
import signal
import subprocess
import threading
import time
import uuid

SCHEMAS = tuple('cycling_platform_' + n for n in ('admin', 'raw', 'reference', 'silver', 'gold'))
IMAGE = 'sha256:24e76fcec8c003a0362d0dd53f4806e7e79458d7fdeaf47437760e19496f5a9c'
ENV = {'PATH': '/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin', 'HOME': str(Path.home())}
ADAPTER = Path(__file__).with_name('maintenance_capture_source.sh').read_text()


class CaptureError(RuntimeError):
    pass


def atomic_json(path, value):
    data = json.dumps(value, indent=2, sort_keys=True).encode() + b'\n'
    tmp = path.with_suffix('.new')
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
        directory = os.open(path.parent, os.O_RDONLY)
        try:
            os.fsync(directory)
        finally:
            os.close(directory)
    finally:
        tmp.unlink(missing_ok=True)


def file_hash(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(65536), b''):
            h.update(chunk)
    return h.hexdigest()


class Source:
    def __init__(self, project):
        if not re.fullmatch(r'db2-m1[a-z0-9]{1,18}', project):
            raise CaptureError('only fresh M1 DB.2 project identities are accepted')
        self.project = project
        self.container = project + '-source-1'
        self.docker = ['docker', '--context', 'desktop-linux']
        endpoint = self.command(['context', 'inspect', 'desktop-linux', '--format', '{{.Endpoints.docker.Host}}']).strip()
        if endpoint != 'unix://' + str(Path.home() / '.docker/run/docker.sock'):
            raise CaptureError('not local Docker Desktop')
        row = json.loads(self.command(['inspect', self.container]))[0]
        labels = row['Config']['Labels']
        if (labels.get('org.cycling.db-assurance') != 'db2' or
                labels.get('com.docker.compose.project') != project or
                labels.get('com.docker.compose.service') != 'source' or row['Image'] != IMAGE or
                row['HostConfig']['PortBindings'] or
                set(row['NetworkSettings']['Networks']) != {project + '_isolated'} or
                row.get('State', {}).get('Health', {}).get('Status') != 'healthy'):
            raise CaptureError('source isolation/image mismatch')
        network = json.loads(self.command(['network', 'inspect', project + '_isolated']))[0]
        if not network['Internal']:
            raise CaptureError('network not internal')
        # Pin resolved ID for all subsequent calls, never a mutable name.
        self.container = row['Id']
        self.identity = {'container': row['Id'], 'image': row['Image'], 'project': project}

    def command(self, args, timeout=15):
        p = subprocess.run(self.docker + args, env=ENV, capture_output=True, timeout=timeout)
        if p.returncode:
            raise CaptureError('Docker operation failed: ' + p.stderr.decode(errors='replace')[:500])
        return p.stdout.decode()

    def start(self, action, *args):
        return subprocess.Popen(self.docker + ['exec', '-i', '-e', 'M1_DISPOSABLE_DB2=1',
                                self.container, 'bash', '-c', ADAPTER, 'm1', action, *args],
                                env=ENV, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT if action == "holder" else subprocess.PIPE)

    def call(self, action, *args, timeout=10):
        p = self.start(action, *args)
        try:
            out, err = p.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            p.kill()
            p.communicate()
            raise CaptureError('adapter deadline: ' + action)
        if p.returncode:
            raise CaptureError('adapter failed: ' + action + ' ' + err.decode(errors='replace')[:1000])
        return out.decode()

    def resolved(self, timeout=10):
        return self.call('observe', timeout=timeout).strip() == '0'


class Holder:
    def __init__(self, source):
        self.source = source
        self.epoch = source.call('epoch').strip()
        self.events = []
        self.closed = False
        self.resource = uuid.uuid4().hex
        self.process = source.start('holder', self.resource)
        self.lines = queue.Queue()
        self.errors = []
        def consume():
            for line in iter(self.process.stdout.readline, b''):
                self.lines.put(line.decode(errors='replace').rstrip())
            self.lines.put(None)
        threading.Thread(target=consume, daemon=True).start()
        self.connection = self.query('SELECT CONNECTION_ID();', 5)[0]

    def query(self, sql, seconds):
        token = 'M1_' + uuid.uuid4().hex
        self.process.stdin.write((sql + '\nSELECT "' + token + '";\n').encode())
        self.process.stdin.flush()
        end = time.monotonic() + seconds
        rows = []
        while True:
            try:
                line = self.lines.get(timeout=max(0.001, end - time.monotonic()))
            except queue.Empty:
                raise CaptureError('holder acknowledgement deadline')
            if line is None:
                raise CaptureError('holder lost')
            if line == token:
                # An ordered successful query after errors cannot rescue failed acquisition.
                if self.errors:
                    raise CaptureError('holder SQL error: ' + ''.join(self.errors)[:1000])
                return rows
            if line.startswith('ERROR'):
                self.errors.append(line)
            rows.append(line)

    def alive(self):
        if self.process.poll() is not None or self.lines.queue and None in self.lines.queue:
            raise CaptureError('holder lost')

    def close(self, seconds=5, cancel=False):
        if self.closed:
            return
        end = time.monotonic() + seconds
        self.events.append({'event': 'close_requested', 'at': time.monotonic(), 'cancel': cancel})
        if not cancel and self.process.poll() is None:
            self.process.stdin.close()
            try:
                self.process.wait(timeout=min(.3, max(.01, end-time.monotonic())))
            except subprocess.TimeoutExpired:
                cancel = True
        if cancel or self.process.poll() is None:
            self.events.append({'event': 'owned_session_cancel_requested', 'at': time.monotonic()})
            self.source.call('cancel-holder', self.resource, self.connection, self.epoch,
                             timeout=max(.01, end-time.monotonic()))
        while time.monotonic() < end:
            if self.source.call('holder-gone', self.connection,
                                timeout=max(.01, end-time.monotonic())).strip() == '0':
                self.events.append({'event': 'owned_session_gone', 'at': time.monotonic()})
                self.closed = True
                break
            time.sleep(.02)
        if not self.closed:
            raise CaptureError('owned holder session termination unconfirmed')
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait(timeout=max(.01, end-time.monotonic()))
        for pipe in (self.process.stdin, self.process.stdout):
            if pipe and not pipe.closed:
                pipe.close()


def stream(source, holder, capture, db, path, deadline, fault=None, checkpoint=None):
    """At most 64 KiB in our transfer buffer; OS pipes provide backpressure."""
    src = source.start('dump', capture, db)
    with path.open('xb') as destination:
        gzip = subprocess.Popen(['gzip', '-c'], stdin=subprocess.PIPE, stdout=destination,
                                stderr=subprocess.PIPE, env=ENV)
        selector = selectors.DefaultSelector()
        for pipe in (src.stdout, src.stderr, gzip.stdin):
            os.set_blocking(pipe.fileno(), False)
        selector.register(src.stdout, selectors.EVENT_READ, 'data')
        selector.register(src.stderr, selectors.EVENT_READ, 'error')
        pending = b''
        eof = False
        errors = bytearray()
        count = 0
        high = 0
        started = time.monotonic()
        fired = False
        try:
            while not eof or pending:
                holder.alive()
                if time.monotonic() > deadline:
                    raise CaptureError('capture deadline')
                if gzip.poll() is not None:
                    raise CaptureError('destination compressor exited early')
                if pending:
                    try:
                        n = os.write(gzip.stdin.fileno(), pending)
                        pending = pending[n:]
                    except BlockingIOError:
                        pass
                # Do not read another source block while the destination is backpressured.
                for key, _ in selector.select(0.03):
                    if key.data == 'data' and not pending:
                        data = os.read(src.stdout.fileno(), 65536)
                        if not data:
                            eof = True
                            selector.unregister(src.stdout)
                        else:
                            pending = data
                            count += len(data)
                            high = max(high, len(pending))
                    elif key.data == 'error':
                        data = os.read(src.stderr.fileno(), 4096)
                        if not data:
                            selector.unregister(src.stderr)
                        else:
                            errors.extend(data)
                            if len(errors) > 16384:
                                raise CaptureError('source diagnostic limit')
                if checkpoint and count >= 65536 and not fired:
                    fired = True
                    checkpoint(src, gzip, count)
                if fault == 'slow-destination':
                    time.sleep(0.005)
            gzip.stdin.close()
            remaining = max(0.01, deadline - time.monotonic())
            src.wait(timeout=remaining)
            gzip.wait(timeout=max(0.01, deadline - time.monotonic()))
            destination.flush()
            os.fsync(destination.fileno())
            # Drain fixed bounded native result diagnostics after EOF.
            errors.extend(src.stderr.read() or b'')
            marker = ('M1_SOURCE_RESULT ' + db + ' 0').encode()
            if src.returncode or gzip.returncode or marker not in errors:
                raise CaptureError('source/destination failed or source terminal receipt missing')
            if not source.resolved():
                raise CaptureError('source work unresolved')
            return {'database': db, 'source_exit': src.returncode, 'compressor_exit': gzip.returncode,
                    'uncompressed_bytes': count, 'buffer_high_water': high,
                    'seconds': round(time.monotonic() - started, 6)}
        finally:
            selector.close()
            if src.poll() is None:
                src.kill()
                src.wait()
            if gzip.poll() is None:
                gzip.kill()
                gzip.wait()
            for pipe in (src.stdin, src.stdout, src.stderr, gzip.stdin, gzip.stderr):
                if pipe and not pipe.closed:
                    pipe.close()


class Capture:
    def __init__(self, source, output, acquire_seconds=5, capture_seconds=30,
                 cancel_seconds=5, fault=None):
        self.source = source
        self.output = Path(output)
        if self.output.exists() or self.output.is_symlink():
            raise CaptureError('output identity already exists; no resume or reacquisition')
        self.output.mkdir(mode=0o700)
        self.path = self.output / 'state.json'
        self.acquire_seconds = acquire_seconds
        self.capture_seconds = capture_seconds
        self.cancel_seconds = cancel_seconds
        self.fault = fault
        self.holder = None
        self.current = None
        self.attestation_durable = False
        self.state = {'format': 'm1-disposable-v1', 'capture_id': uuid.uuid4().hex,
                      'source': source.identity, 'capture_validity': 'UNATTESTED',
                      'package': 'UNSEALED', 'resolution': 'UNRESOLVED',
                      'release': 'NOT_ACQUIRED', 'maintenance_reopening': 'NOT_IMPLEMENTED',
                      'phase': 'PREPARED', 'reads': [], 'invalid_reasons': []}
        self.persist()

    def persist(self):
        atomic_json(self.path, self.state)

    def run(self):
        try:
            if not self.source.resolved():
                raise CaptureError('disposable source not exclusive: existing cycling sessions')
            self.state['versions_options'] = self.source.call('versions')
            self.holder = Holder(self.source)
            self.state['holder_connection'] = self.holder.connection
            self.state['phase'] = 'ACQUIRING'
            self.persist()
            self.holder.query('SET SESSION lock_wait_timeout=30; FLUSH TABLES WITH READ LOCK;', self.acquire_seconds)
            self.state['release'] = 'HELD'
            self.state['phase'] = 'CAPTURING'
            self.persist()
            end = time.monotonic() + self.capture_seconds
            for i, db in enumerate(SCHEMAS):
                self.current = db
                def checkpoint(src, compressor, count):
                    if i != 2:
                        return
                    self.state['checkpoint'] = {'read': 3, 'bytes': count,
                                                'transport_pid': src.pid, 'compressor_pid': compressor.pid}
                    self.persist()
                    hook = self.output / 'third-read.wait'
                    if self.fault in ('holder-loss', 'source-worker', 'transport', 'compressor', 'deadline', 'pause-third'):
                        hook.write_text('ready\n')
                        if self.fault == 'pause-third':
                            while not (self.output / 'third-read.continue').exists():
                                if time.monotonic() >= end:
                                    raise CaptureError('capture deadline during qualification pause')
                                time.sleep(.01)
                        if self.fault == 'holder-loss':
                            self.holder.close()
                            raise CaptureError('injected holder loss during third read')
                        if self.fault == 'source-worker':
                            self.source.call('cancel', self.state['capture_id'], db)
                        elif self.fault == 'transport':
                            src.kill()
                        elif self.fault == 'compressor':
                            compressor.kill()
                        elif self.fault == 'deadline':
                            raise CaptureError('capture deadline (injected stalled destination)')
                result = stream(self.source, self.holder, self.state['capture_id'], db,
                                self.output / (db + '.sql.gz'), end, self.fault, checkpoint)
                self.state['reads'].append(result)
                self.current = None
                self.persist()
            self.state['metadata'] = self.source.call('metadata', timeout=max(0.01, end-time.monotonic()))
            if not self.source.resolved():
                raise CaptureError('source work unresolved at end')
            self.state['registration'] = 'CLOSED'
            self.state['phase'] = 'ATTESTING'
            if self.holder.query('SELECT CONNECTION_ID();', max(.01, end-time.monotonic())) != [self.holder.connection]:
                raise CaptureError('original session mismatch')
            if self.fault == 'attestation-persistence':
                raise CaptureError('injected durable-attestation persistence fault')
            self.state['capture_validity'] = 'ATTESTED'
            self.state['phase'] = 'ATTESTED'
            self.persist()  # Must finish before any release request.
            self.attestation_durable = True
            self.state['resolution'] = 'RESOLVED'
            self.release()
            if self.fault == 'package':
                raise CaptureError('injected post-attestation package failure')
            self.seal()
            self.state['phase'] = 'COMPLETE'
            self.persist()
            return True
        except (Exception, KeyboardInterrupt) as error:
            if not self.attestation_durable:
                self.state['capture_validity'] = 'INVALID'
            self.state['invalid_reasons'].append(str(error))
            self.state['phase'] = 'FAILED'
            # An attempted attestation that failed to persist is never proof.
            if self.fault == 'attestation-persistence':
                self.state['capture_validity'] = 'INVALID'
            try:
                self.persist()
            except OSError:
                pass
            self.resolve_failure()
            return False
        finally:
            if self.holder and self.state['resolution'] == 'RESOLVED':
                try:
                    self.holder.close(self.cancel_seconds, cancel=self.state['release'] == 'NOT_ACQUIRED')
                except Exception as error:
                    self.state['resolution'] = 'UNRESOLVED'
                    self.state['release'] = 'UNKNOWN'
                    self.state['invalid_reasons'].append(str(error))
                    self.persist()
                    raise
                finally:
                    self.state['holder_events'] = self.holder.events
                    self.persist()

    def release(self):
        if self.state['resolution'] != 'RESOLVED':
            raise CaptureError('refuse release with unresolved source work')
        self.state['phase'] = 'RELEASING'
        self.persist()
        self.holder.query('UNLOCK TABLES;', self.cancel_seconds)
        if self.fault == 'release-ack':
            self.state['release'] = 'UNKNOWN'
            self.persist()
            raise CaptureError('injected lost release acknowledgement')
        self.state['release'] = 'RELEASED'
        self.persist()

    def resolve_failure(self):
        end = time.monotonic() + self.cancel_seconds
        try:
            if self.current:
                self.source.call('cancel', self.state['capture_id'], self.current,
                                 timeout=max(.01, end-time.monotonic()))
            while time.monotonic() < end:
                if self.source.resolved(timeout=max(.01, end-time.monotonic())):
                    self.state['resolution'] = 'RESOLVED'
                    break
                time.sleep(.03)
            if self.state['resolution'] == 'RESOLVED' and self.holder and self.holder.process.poll() is None:
                if self.state['release'] == 'NOT_ACQUIRED':
                    self.holder.close(max(.01, end-time.monotonic()), cancel=True)
                    self.state['release'] = 'CANCELLED'
                elif self.state['release'] != 'UNKNOWN':
                    self.release()
            elif self.holder and self.holder.process.poll() is not None:
                self.state['release'] = 'LOST'
        except Exception as error:
            self.state['invalid_reasons'].append('resolution: ' + str(error))
        try:
            self.persist()
        except OSError:
            pass

    def seal(self):
        import gzip
        files = []
        for read in self.state['reads']:
            path = self.output / (read['database'] + '.sql.gz')
            size = 0
            with gzip.open(path, 'rb') as f:
                for chunk in iter(lambda: f.read(65536), b''):
                    size += len(chunk)
            if size != read['uncompressed_bytes']:
                raise CaptureError('uncompressed size mismatch')
            files.append({'database': read['database'], 'file': path.name,
                          'sha256': file_hash(path),
                          'compressed_bytes': path.stat().st_size, 'uncompressed_bytes': size})
        atomic_json(self.output / 'manifest.json', {'capture_id': self.state['capture_id'], 'files': files})
        (self.output / 'SHA256SUMS').write_text(''.join(f['sha256']+'  '+f['file']+'\n' for f in files))
        self.state['package'] = 'SEALED'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('project')
    parser.add_argument('output')
    parser.add_argument('--acquire-seconds', type=float, default=5)
    parser.add_argument('--capture-seconds', type=float, default=30)
    parser.add_argument('--cancel-seconds', type=float, default=5)
    args = parser.parse_args()
    if min(args.acquire_seconds, args.capture_seconds, args.cancel_seconds) <= 0:
        parser.error('deadlines must be positive')
    source = Source(args.project)
    capture = Capture(source, args.output, args.acquire_seconds, args.capture_seconds, args.cancel_seconds)
    def interrupted(*_):
        raise CaptureError('controller interrupted')
    signal.signal(signal.SIGTERM, interrupted)
    ok = capture.run()
    print(json.dumps(capture.state, sort_keys=True))
    return 0 if ok else 1


if __name__ == '__main__':
    raise SystemExit(main())
