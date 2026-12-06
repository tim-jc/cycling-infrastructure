import os,sys,subprocess as sp,time,threading,queue,socket,json,hashlib,gzip,pathlib,uuid
P=pathlib.Path('/private/tmp/be1b2-evidence'); HOME=os.path.expanduser('~')
ENV={'PATH':'/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin','HOME':HOME}
D=['docker','--context','desktop-linux']; SOURCE='db2-be1b2-source-1'; TARGET='db2-be1b2-restore-1'
report=[]; sessions=[]
def run(cmd,**kw): return sp.run(cmd,env=ENV,capture_output=True,text=True,timeout=kw.pop('timeout',35),**kw)
def record(name,**v):
 report.append(dict(experiment=name,**v)); (P/'results.json').write_text(json.dumps(report,indent=2)); print(name,json.dumps(v),flush=True)
class Session:
 def __init__(self,role='ordinary',target=SOURCE):
  self.role=role; self.buf=queue.Queue(); self.id=None
  auth='export MYSQL_PWD="$MARIADB_ROOT_PASSWORD"; exec mariadb --no-defaults -uroot' if role=='root' else 'export MYSQL_PWD="$MARIADB_PASSWORD"; exec mariadb --no-defaults -ucycling'
  self.p=sp.Popen(D+['exec','-i',target,'sh','-c',auth+' --batch --skip-column-names --unbuffered --force'],env=ENV,stdin=sp.PIPE,stdout=sp.PIPE,stderr=sp.STDOUT,text=True,bufsize=1)
  def reader():
   for line in self.p.stdout:self.buf.put(line.rstrip())
  threading.Thread(target=reader,daemon=True).start(); sessions.append(self)
  self.id=self.sql('SELECT CONNECTION_ID();')[0]; self.sql('SET SESSION lock_wait_timeout=2; SET SESSION innodb_lock_wait_timeout=2;')
 def start(self,sql):
  mark='MARK'+uuid.uuid4().hex; self.p.stdin.write(sql+'\nSELECT "'+mark+'";\n'); self.p.stdin.flush(); return mark
 def finish(self,mark,timeout=15):
  out=[]; end=time.monotonic()+timeout
  while time.monotonic()<end:
   try: line=self.buf.get(timeout=max(.01,end-time.monotonic()))
   except queue.Empty:break
   if line==mark:return out
   out.append(line)
  
  if timeout>5 and self.id is not None:
   k=run(D+['exec',SOURCE,'sh','-c','MYSQL_PWD="$MARIADB_ROOT_PASSWORD" mariadb --no-defaults -uroot -e "KILL QUERY '+self.id+'"'])
   return out+['EXPERIMENT_DEADLINE: KILL QUERY issued after '+str(timeout)+' seconds']+self.finish(mark,5)
  raise RuntimeError('session deadline '+self.role+' '+repr(out))
 def sql(self,sql,timeout=15):return self.finish(self.start(sql),timeout)
 def close(self):
  if self.p.poll() is None:
   try:self.p.stdin.write('quit\n');self.p.stdin.flush();self.p.wait(timeout=3)
   except Exception:self.p.kill()

report=json.loads((P/'results.json').read_text())
root=Session('root'); observer=Session('root'); ordinary=Session(); reader=Session(); holder=Session('root')
def wait(s):
 end=time.monotonic()+5
 while time.monotonic()<end:
  out=observer.sql('SELECT STATE FROM information_schema.PROCESSLIST WHERE ID='+s.id+';')
  if out and 'lock' in out[0].lower():return out
  time.sleep(.02)
 return out
ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=10; UPDATE cycling_platform_gold.be_state SET v=10; SET SESSION lock_wait_timeout=30; START TRANSACTION; UPDATE cycling_platform_raw.be_state SET v=20; UPDATE cycling_platform_gold.be_state SET v=20;')
t=time.monotonic();acq=holder.sql('FLUSH TABLES WITH READ LOCK;');acqsec=time.monotonic()-t
m=ordinary.start('COMMIT;');waiting=wait(ordinary);visible=reader.sql('SELECT r.v,g.v FROM cycling_platform_raw.be_state r JOIN cycling_platform_gold.be_state g USING(id);');holder.sql('UNLOCK TABLES;');committed=ordinary.finish(m)
record('E01_release_supplement',acquisition_seconds=round(acqsec,4),acquire=acq,commit_wait=waiting,visible_during=visible,commit_after_release=committed,visible_after=reader.sql('SELECT r.v,g.v FROM cycling_platform_raw.be_state r JOIN cycling_platform_gold.be_state g USING(id);'))
ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=10; UPDATE cycling_platform_gold.be_state SET v=10; SET SESSION lock_wait_timeout=2;');holder.sql('FLUSH TABLES WITH READ LOCK;')
aria=ordinary.sql('UPDATE cycling_platform_raw.be_nontransactional SET v=99 WHERE id=1;');ledger=ordinary.sql("UPDATE cycling_platform_admin.schema_migration SET migration_checksum=REPEAT('b',64);")
record('E02_engine_supplement',aria_write=aria,ledger_write=ledger,aria_after=reader.sql('SELECT * FROM cycling_platform_raw.be_nontransactional;'),ledger_after=reader.sql('SELECT * FROM cycling_platform_admin.schema_migration;'))
# proxy for actual local client, Docker-internal TCP only
pwd=run(D+['exec',SOURCE,'sh','-c','printf %s "$MARIADB_PASSWORD"']).stdout
sockpath=str(P/'relay.sock'); pathlib.Path(sockpath).unlink(missing_ok=True); listener=socket.socket(socket.AF_UNIX);listener.bind(sockpath);os.chmod(sockpath,0o600);listener.listen(8)
pausefile=None; pauseevent=threading.Event(); resumeevent=threading.Event(); proxies=[]
def relay(c):
 proc=sp.Popen(D+['exec','-i',SOURCE,'bash','-c','exec 3<>/dev/tcp/127.0.0.1/3306; cat <&3 & child=$!; cat >&3; kill "$child" 2>/dev/null; wait "$child" 2>/dev/null'],env=ENV,stdin=sp.PIPE,stdout=sp.PIPE,stderr=sp.DEVNULL);proxies.append(proc)
 def inward():
  try:
   while True:
    b=c.recv(65536)
    if not b:break
    proc.stdin.write(b);proc.stdin.flush()
  except Exception:pass
  finally:
   try:proc.stdin.close()
   except Exception:pass
 threading.Thread(target=inward,daemon=True).start()
 try:
  while True:
   b=os.read(proc.stdout.fileno(),32768)
   if not b:break
   if pausefile is not None and pausefile.exists() and pausefile.stat().st_size>20000 and not resumeevent.is_set():
    pauseevent.set();resumeevent.wait(15)
   c.sendall(b)
 except Exception:pass
 finally:
  c.close()
  try:proc.wait(timeout=2)
  except Exception:proc.kill()
def accept():
 while True:
  try:c,_=listener.accept()
  except Exception:return
  threading.Thread(target=relay,args=(c,),daemon=True).start()
threading.Thread(target=accept,daemon=True).start()
client='/opt/homebrew/bin/mariadb-dump'
base=[client,'--no-defaults','--protocol=SOCKET','--socket='+sockpath,'--user=cycling','--default-character-set=utf8mb4','--single-transaction','--quick','--routines','--triggers']

ordinary.sql('SET SESSION lock_wait_timeout=30;');m=ordinary.start('ALTER TABLE cycling_platform_raw.be_state ADD COLUMN queued2 INT;');waiting=wait(ordinary)
metadata=reader.sql('SHOW CREATE TABLE cycling_platform_raw.be_state; SELECT * FROM cycling_platform_admin.schema_migration;')
f=P/'queued-ddl-dump.sql';env=dict(ENV,MYSQL_PWD=pwd);t=time.monotonic();pr=sp.Popen(base+['cycling_platform_raw'],env=env,stdout=open(f,'wb'),stderr=open(str(f)+'.stderr','wb'));rc=pr.wait(timeout=12)
kill=observer.sql('KILL QUERY '+ordinary.id+';');out=ordinary.finish(m)
record('E06_capture_supplement',ddl_wait=waiting,metadata_during_queue=metadata,dump_exit=rc,dump_seconds=round(time.monotonic()-t,3),dump_bytes=f.stat().st_size,ddl_cancellation=out)
holder.sql('UNLOCK TABLES;')
restored=Session(target=TARGET)
record('E05_settings_supplement',restored=restored.sql("SELECT VERSION(),@@global.sql_mode,@@global.time_zone; SELECT SCHEMA_NAME,DEFAULT_CHARACTER_SET_NAME,DEFAULT_COLLATION_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME LIKE 'cycling_platform_%' ORDER BY 1; SELECT TABLE_SCHEMA,TABLE_NAME,ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA LIKE 'cycling_platform_%' AND TABLE_TYPE='BASE TABLE' ORDER BY 1,2; SELECT COUNT(*),SUM(LENGTH(payload)) FROM cycling_platform_reference.be_payload; SELECT DEFINER,SECURITY_TYPE FROM information_schema.VIEWS WHERE TABLE_NAME='be_view'; SELECT DEFINER,SECURITY_TYPE FROM information_schema.ROUTINES WHERE ROUTINE_NAME='be_proc';"))
record('E07_mixed_dump_evidence',raw_has_old='(1,10)' in (P/'interrupted/raw.sql').read_text(),gold_has_new='(1,77)' in (P/'interrupted/gold.sql').read_text())
for s in sessions:s.close()
listener.close()
for pr in proxies:
 if pr.poll() is None:pr.kill()
