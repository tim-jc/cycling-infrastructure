#!/usr/bin/env python3
"""Real disposable integration cases, plus persistence/identity safeguards."""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import signal
import sys
import time
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('capture', ROOT / 'scripts/maintenance_capture.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
PROJECT = os.environ.get('M1_TEST_PROJECT', '')
OUT = Path(os.environ.get('M1_TEST_OUTPUT', '/nonexistent'))


@unittest.skipUnless(PROJECT.startswith('db2-m1') and OUT.is_dir(), 'explicit disposable launcher required')
class Integration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = m.Source(PROJECT)
        cls.evidence = []
        # The fixture itself never reads host credentials; only DB.2-generated values.
        sql = []
        for db in m.SCHEMAS:
            sql += [f'CREATE TABLE {db}.m1_state(id INT PRIMARY KEY,v INT) ENGINE=InnoDB;',
                    f'INSERT INTO {db}.m1_state VALUES(1,10);']
        sql += ["CREATE TABLE cycling_platform_admin.m1_ledger(version INT PRIMARY KEY,checksum CHAR(64));",
                "INSERT INTO cycling_platform_admin.m1_ledger VALUES(1,REPEAT('a',64));",
                'CREATE TABLE cycling_platform_raw.m1_aria(id INT PRIMARY KEY,v INT) ENGINE=Aria;',
                'INSERT INTO cycling_platform_raw.m1_aria VALUES(1,10);',
                'CREATE DEFINER=`cycling`@`%` VIEW cycling_platform_admin.m1_view AS SELECT r.id,r.v AS raw_v,g.v AS gold_v FROM cycling_platform_raw.m1_state r JOIN cycling_platform_gold.m1_state g USING(id);',
                'CREATE DEFINER=`cycling`@`%` PROCEDURE cycling_platform_raw.m1_proc() SELECT v FROM cycling_platform_raw.m1_state;',
                'CREATE TABLE cycling_platform_silver.m1_audit(id INT);',
                'CREATE DEFINER=`cycling`@`%` TRIGGER cycling_platform_silver.m1_trigger AFTER INSERT ON cycling_platform_silver.m1_state FOR EACH ROW INSERT INTO cycling_platform_silver.m1_audit VALUES(NEW.id);',
                'CREATE TABLE cycling_platform_reference.m1_payload(id INT PRIMARY KEY,payload TEXT);',
                "INSERT INTO cycling_platform_reference.m1_payload SELECT seq,REPEAT('x',2048) FROM seq_1_to_12000;"]
        cls.sql('USE cycling_platform_reference;' + ' '.join(sql))

    @classmethod
    def sql(cls, text, container=None):
        p = subprocess.run(cls.source.docker + ['exec', '-i', container or cls.source.container, 'sh', '-c',
                           'export MYSQL_PWD="$MARIADB_ROOT_PASSWORD"; exec mariadb --no-defaults -uroot --batch --skip-column-names'],
                           input=text.encode(), env=m.ENV, capture_output=True, timeout=15)
        if p.returncode:
            raise AssertionError(p.stderr.decode())
        return p.stdout.decode().strip()

    def capture(self, name, fault=None, **kwargs):
        c = m.Capture(self.source, OUT / name, fault=fault, **kwargs)
        started = time.monotonic()
        ok = c.run()
        self.evidence.append({'case': name, 'ok': ok, 'seconds': round(time.monotonic()-started, 6), 'state': c.state})
        (OUT / 'results.json').write_text(json.dumps(self.evidence, indent=2))
        return c, ok

    def tearDown(self):
        self.assertTrue(self.source.resolved(), 'STOP: surviving owned source session')
        self.assertEqual(self.sql("SELECT COUNT(*) FROM information_schema.PROCESSLIST WHERE USER='root' AND ID<>CONNECTION_ID();"),
                         '0', 'STOP: unresolved fixture holder/blocker')
        (OUT/'results.json').write_text(json.dumps(self.evidence, indent=2))

    def test_01_success_restore_and_no_admin_effects(self):
        before = self.sql("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='cycling_platform_admin';")
        # Blocking is checked using actual independent sessions while holder owns FTWRL.
        h = m.Holder(self.source)
        try:
            h.query('FLUSH TABLES WITH READ LOCK;', 5)
            for user, password in [('cycling', 'MARIADB_PASSWORD'), ('root', 'MARIADB_ROOT_PASSWORD')]:
                p = subprocess.run(self.source.docker + ['exec', self.source.container, 'sh', '-c',
                    f'export MYSQL_PWD="${password}"; exec mariadb --no-defaults -u{user} --batch -e "SET SESSION lock_wait_timeout=1; UPDATE cycling_platform_raw.m1_state SET v=99;"'],
                    env=m.ENV, capture_output=True, timeout=5)
                self.assertNotEqual(p.returncode, 0)
                self.assertIn(b'1205', p.stderr)
        finally:
            h.query('UNLOCK TABLES;', 3)
            h.close()
        c, ok = self.capture('success', 'slow-destination')
        self.assertTrue(ok, c.state)
        self.assertEqual(c.state['capture_validity'], 'ATTESTED')
        self.assertEqual(c.state['package'], 'SEALED')
        self.assertEqual(c.state['release'], 'RELEASED')
        self.assertEqual(len(c.state['reads']), 5)
        self.assertLessEqual(max(r['buffer_high_water'] for r in c.state['reads']), 65536)
        self.assertEqual(before, self.sql("SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA='cycling_platform_admin';"))
        # DB.4A native set naming without rewriting any SQL.
        staged = OUT / 'restore-input'
        staged.mkdir()
        prefix = '2026-12-07_120000'
        import shutil
        for db in m.SCHEMAS:
            shutil.copyfile(c.output/(db+'.sql.gz'), staged/(prefix+'_'+db+'.sql.gz'))
        (staged/'SHA256SUMS').write_text(''.join(m.file_hash(f)+'  '+f.name+'\n' for f in sorted(staged.glob('*.sql.gz'))))
        started = time.monotonic()
        p = subprocess.run(['bash', str(ROOT/'scripts/restore_platform_database.sh'), '--confirm-empty-target',
                            '--db2-project', PROJECT, '--manifest', str(staged/'SHA256SUMS'), str(staged/prefix)],
                           env=m.ENV, capture_output=True, timeout=90)
        (OUT/'restore.log').write_bytes(p.stdout+p.stderr)
        self.assertEqual(p.returncode, 0, (p.stdout+p.stderr).decode())
        restored = PROJECT+'-restore-1'
        self.assertEqual(self.sql('SELECT * FROM cycling_platform_admin.m1_view;', restored), '1\t10\t10')
        self.assertEqual(self.sql('CALL cycling_platform_raw.m1_proc();', restored), '10')
        self.assertEqual(self.sql('SELECT * FROM cycling_platform_raw.m1_aria;', restored), '1\t10')
        self.assertEqual(self.sql('SELECT COUNT(*),SUM(LENGTH(payload)) FROM cycling_platform_reference.m1_payload;', restored), '12000\t24576000')
        definitions=self.sql("SELECT DEFINER,SECURITY_TYPE FROM information_schema.VIEWS WHERE TABLE_NAME='m1_view'; SELECT DEFINER,SECURITY_TYPE FROM information_schema.ROUTINES WHERE ROUTINE_NAME='m1_proc'; SELECT DEFINER,ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_NAME='m1_trigger';",restored)
        self.assertIn('cycling@%\tDEFINER',definitions)
        self.assertNotIn('root@',definitions)
        self.assertEqual(self.sql('SELECT checksum FROM cycling_platform_admin.m1_ledger;',restored),'a'*64)
        (OUT/'restored-definitions.txt').write_text(definitions+'\n')
        self.sql('INSERT INTO cycling_platform_silver.m1_state VALUES(2,10);', restored)
        self.assertEqual(self.sql('SELECT * FROM cycling_platform_silver.m1_audit;', restored), '2')
        (OUT/'restore-verification.json').write_text(json.dumps({'exit': p.returncode, 'seconds': time.monotonic()-started,
            'view': True, 'routine': True, 'trigger': True, 'aria': True, 'payload': True, 'bootstrap': False}))

    def test_02_interruptions(self):
        for fault in ('holder-loss', 'source-worker', 'transport', 'compressor', 'deadline', 'attestation-persistence'):
            with self.subTest(fault=fault):
                c, ok = self.capture(fault, fault)
                self.assertFalse(ok)
                self.assertEqual(c.state['capture_validity'], 'INVALID')
                self.assertNotEqual(c.state['package'], 'SEALED')
                self.assertEqual(c.state['resolution'], 'RESOLVED', c.state)
                before = c.path.read_bytes()
                with self.assertRaises(m.CaptureError):
                    m.Capture(self.source, c.output)
                self.assertEqual(c.path.read_bytes(), before)
                self.assertEqual(self.sql('SELECT v FROM cycling_platform_raw.m1_state;'), '10')

    def test_03_post_attestation_faults(self):
        for fault in ('package', 'release-ack'):
            c, ok = self.capture(fault, fault)
            self.assertFalse(ok)
            self.assertEqual(c.state['capture_validity'], 'ATTESTED')
            self.assertEqual(c.state['package'], 'UNSEALED')
            self.assertEqual(c.state['release'], 'UNKNOWN' if fault == 'release-ack' else 'RELEASED')

    def test_04_acquisition_deadline(self):
        # Independent root session holds a write table lock, blocking FTWRL.
        blocker = m.Holder(self.source)
        blocker.query('LOCK TABLES cycling_platform_raw.m1_state WRITE;', 5)
        try:
            c, ok = self.capture('acquisition-timeout', acquire_seconds=.2, cancel_seconds=3)
            self.assertFalse(ok)
            self.assertEqual(c.state['capture_validity'], 'INVALID')
            self.assertEqual(c.state['release'], 'CANCELLED')
            self.assertEqual(self.source.call('holder-gone', c.holder.connection).strip(), '0')
            self.assertEqual(blocker.query('SELECT CONNECTION_ID();', 3), [blocker.connection])
        finally:
            blocker.query('UNLOCK TABLES;', 3)
            blocker.close()

    def test_05_real_unresolved_does_not_unlock(self):
        c = m.Capture(self.source, OUT/'unresolved')
        c.holder = m.Holder(self.source)
        c.holder.query('FLUSH TABLES WITH READ LOCK;', 3)
        c.state['release'] = 'HELD'
        c.state['capture_validity'] = 'INVALID'
        worker = self.source.start('dump', c.state['capture_id'], 'cycling_platform_reference')
        try:
            self.assertTrue(worker.stdout.read(65536))
            self.source.call('pause', c.state['capture_id'], 'cycling_platform_reference')
            self.assertFalse(self.source.resolved())
            c.cancel_seconds = .2
            c.resolve_failure()
            self.assertEqual(c.state['resolution'], 'UNRESOLVED')
            self.assertEqual(c.state['release'], 'HELD')
            self.assertEqual(c.state['capture_validity'], 'INVALID')
            self.assertEqual(c.holder.query('SELECT CONNECTION_ID();', 2), [c.holder.connection])
            self.evidence.append({'case': 'real-unresolved', 'state': dict(c.state),
                                  'observed_cycling_session': True, 'worker_pid': worker.pid})
        finally:
            self.source.call('cancel', c.state['capture_id'], 'cycling_platform_reference')
            worker.communicate(timeout=3)
            end = time.monotonic()+3
            while not self.source.resolved() and time.monotonic()<end:
                time.sleep(.03)
            self.assertTrue(self.source.resolved(), 'STOP: owned source work unresolved')
            c.state['resolution'] = 'RESOLVED'
            c.cancel_seconds = 3
            c.release()
            c.holder.close()

    def test_06_persistence_and_target_guards(self):
        with self.assertRaises(m.CaptureError):
            m.Source('cycling-prod')
        c = m.Capture(self.source, OUT/'persistence')
        with mock.patch.object(m.os, 'fsync', side_effect=OSError('injected sync failure')):
            with self.assertRaises(OSError):
                c.persist()
        self.assertEqual(c.state['capture_validity'], 'UNATTESTED')
        self.assertFalse((c.output/'manifest.json').exists())
        self.assertTrue(self.source.resolved())

    def test_07_actual_stalled_compressor_deadline(self):
        original = m.stream
        def stalled(source, holder, capture, db, path, deadline, fault=None, checkpoint=None):
            def stop_compressor(src, compressor, count):
                if checkpoint:
                    checkpoint(src, compressor, count)
                if db == 'cycling_platform_reference':
                    os.kill(compressor.pid, signal.SIGSTOP)
            return original(source, holder, capture, db, path, deadline, fault, stop_compressor)
        with mock.patch.object(m, 'stream', side_effect=stalled):
            began = time.monotonic()
            c, ok = self.capture('actual-stall', capture_seconds=2, cancel_seconds=3)
        self.assertFalse(ok)
        self.assertEqual(c.state['capture_validity'], 'INVALID')
        self.assertEqual(c.state['resolution'], 'RESOLVED')
        self.assertLess(time.monotonic()-began, 8)
        self.assertTrue(any('deadline' in x for x in c.state['invalid_reasons']))

    def test_08_controller_interrupt_and_restart_refusal(self):
        output = OUT/'controller-interrupt'
        code = """import importlib.util,signal,sys
from pathlib import Path
s=importlib.util.spec_from_file_location('c',sys.argv[1]);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
c=m.Capture(m.Source(sys.argv[2]),sys.argv[3],fault='pause-third')
def stop(*args): raise m.CaptureError('actual controller SIGTERM')
signal.signal(signal.SIGTERM,stop)
sys.exit(0 if c.run() else 1)
"""
        proc = subprocess.Popen([sys.executable, '-c', code, str(ROOT/'scripts/maintenance_capture.py'),
                                 PROJECT, str(output)], env=m.ENV, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            end = time.monotonic()+12
            while not (output/'third-read.wait').exists() and time.monotonic()<end:
                self.assertIsNone(proc.poll())
                time.sleep(.02)
            self.assertTrue((output/'third-read.wait').exists())
            proc.terminate()
            stdout, stderr = proc.communicate(timeout=8)
            (OUT/'controller-interrupt.stderr').write_bytes(stderr)
            self.assertEqual(proc.returncode, 1, stderr.decode())
            state=json.loads((output/'state.json').read_text())
            self.assertEqual(state['capture_validity'], 'INVALID')
            self.assertEqual(state['resolution'], 'RESOLVED')
            before=(output/'state.json').read_bytes()
            restarted=subprocess.run([sys.executable,str(ROOT/'scripts/maintenance_capture.py'),PROJECT,str(output)],
                                     env=m.ENV,capture_output=True,timeout=8)
            self.assertNotEqual(restarted.returncode,0)
            self.assertIn(b'no resume or reacquisition',restarted.stderr)
            self.assertEqual((output/'state.json').read_bytes(),before)
            fresh=m.Holder(self.source)
            fresh.query('FLUSH TABLES WITH READ LOCK;',3)
            fresh.query('UNLOCK TABLES;',3)
            fresh.close()
            self.assertEqual((output/'state.json').read_bytes(),before)
            self.evidence.append({'case':'controller-interrupt-restart', 'state':state,
                                  'restart_exit':restarted.returncode,'reacquisition_did_not_change_old_bytes':True})
        finally:
            if proc.poll() is None:
                proc.kill();proc.wait()

    def test_09_zero_exit_results_after_holder_loss(self):
        # Deliberately suppress only early liveness detection to exercise mandatory end acknowledgement.
        original = m.stream
        capture_box = {}
        def continued(source, holder, capture, db, path, deadline, fault=None, checkpoint=None):
            def lost(src, compressor, count):
                if checkpoint:
                    checkpoint(src, compressor, count)
                if db == 'cycling_platform_reference':
                    holder.close()
                    self.sql('UPDATE cycling_platform_gold.m1_state SET v=77;')
            return original(source, holder, capture, db, path, deadline, fault, lost)
        try:
            with mock.patch.object(m.Holder, 'alive', return_value=None), mock.patch.object(m,'stream',side_effect=continued):
                c, ok = self.capture('zero-exit-holder-loss')
            self.assertFalse(ok)
            self.assertEqual(len(c.state['reads']),5)
            self.assertTrue(all(r['source_exit']==0 and r['compressor_exit']==0 for r in c.state['reads']))
            self.assertEqual(c.state['capture_validity'],'INVALID')
            import gzip
            raw=gzip.decompress((c.output/'cycling_platform_raw.sql.gz').read_bytes())
            gold=gzip.decompress((c.output/'cycling_platform_gold.sql.gz').read_bytes())
            self.assertIn(b'(1,10)',raw)
            self.assertIn(b'(1,77)',gold)
        finally:
            self.sql('UPDATE cycling_platform_gold.m1_state SET v=10;')

    def test_10_holder_no_reconnect(self):
        holder=m.Holder(self.source)
        try:
            self.sql('KILL CONNECTION '+holder.connection+';')
            with self.assertRaises((m.CaptureError,BrokenPipeError,ValueError)):
                holder.query('SELECT CONNECTION_ID();',1)
            self.assertEqual(self.source.call('holder-gone',holder.connection).strip(),'0')
        finally:
            holder.close()
        self.assertTrue(self.source.resolved())

    def test_11_dump_connection_loss_no_retry(self):
        original = m.stream
        killed = []
        def disconnected(source, holder, capture, db, path, deadline, fault=None, checkpoint=None):
            def disconnect(src, compressor, count):
                if checkpoint:
                    checkpoint(src, compressor, count)
                if db == 'cycling_platform_reference':
                    # Exclusive synthetic source: zero prior cycling sessions, exactly this one dump.
                    identity = self.sql("SELECT ID FROM information_schema.PROCESSLIST WHERE USER='cycling';")
                    self.assertTrue(identity.isdigit(), 'one attributable fixture dump session required')
                    self.sql('KILL CONNECTION '+identity+';')
                    killed.append(identity)
            return original(source, holder, capture, db, path, deadline, fault, disconnect)
        with mock.patch.object(m, 'stream', side_effect=disconnected):
            c, ok = self.capture('dump-connection-loss')
        self.assertFalse(ok)
        self.assertEqual(len(killed),1)
        self.assertEqual(len(c.state['reads']),2)
        self.assertEqual(c.state['capture_validity'],'INVALID')
        self.assertEqual(c.state['resolution'],'RESOLVED')
        self.assertEqual(c.state['release'],'RELEASED')
        self.assertTrue(self.source.resolved())
        self.evidence.append({'case':'dump-session-no-retry','owned_session':killed[0],
                              'completed_prior_reads':2,'state':c.state})


if __name__ == '__main__':
    unittest.main(verbosity=2, failfast=True)
