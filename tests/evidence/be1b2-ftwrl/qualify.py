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
root=Session('root'); observer=Session('root'); ordinary=Session(); reader=Session(); holder=Session('root')
def q(sql):return reader.sql(sql)
def state():return q('SELECT '+','.join('(SELECT v FROM cycling_platform_'+x+'.be_state WHERE id=1)' for x in ['admin','raw','reference','silver','gold'])+';')
def acquire():return holder.sql('FLUSH TABLES WITH READ LOCK;',20)
def release():return holder.sql('UNLOCK TABLES;')
def waitstate(s):
 end=time.monotonic()+6
 while time.monotonic()<end:
  out=observer.sql('SELECT COALESCE(STATE,\'\') FROM information_schema.PROCESSLIST WHERE ID='+s.id+';')
  if out and ('lock' in out[0].lower() or 'flush' in out[0].lower()):return out
  time.sleep(.03)
 return out
schemas=['admin','raw','reference','silver','gold']; setup=[]
for x in schemas:
 setup += [f'CREATE TABLE cycling_platform_{x}.be_state(id INT PRIMARY KEY,v INT) ENGINE=InnoDB;',f'INSERT INTO cycling_platform_{x}.be_state VALUES(1,10);']
setup += ['CREATE TABLE cycling_platform_raw.be_nontransactional(id INT PRIMARY KEY,v INT) ENGINE=Aria;','INSERT INTO cycling_platform_raw.be_nontransactional VALUES(1,10);',"CREATE TABLE cycling_platform_admin.schema_migration(migration_version VARCHAR(40) PRIMARY KEY,migration_checksum CHAR(64));","INSERT INTO cycling_platform_admin.schema_migration VALUES('synthetic',REPEAT('a',64));",'CREATE TABLE cycling_platform_silver.be_audit(id INT);','CREATE TRIGGER cycling_platform_silver.be_trigger AFTER INSERT ON cycling_platform_silver.be_state FOR EACH ROW INSERT INTO cycling_platform_silver.be_audit VALUES(NEW.id);','CREATE PROCEDURE cycling_platform_raw.be_proc() SELECT v FROM cycling_platform_raw.be_state;','CREATE VIEW cycling_platform_admin.be_view AS SELECT a.id,a.v AS raw_v,b.v AS gold_v FROM cycling_platform_raw.be_state a JOIN cycling_platform_gold.be_state b USING(id);','CREATE TABLE cycling_platform_reference.be_payload(id INT PRIMARY KEY,payload TEXT) ENGINE=InnoDB;',"INSERT INTO cycling_platform_reference.be_payload SELECT seq,REPEAT('x',512) FROM seq_1_to_6000;"]
# sequence table needs default database
out=ordinary.sql('USE cycling_platform_reference;'+' '.join(setup)); assert not any('ERROR' in x for x in out),out
record('environment',server=q('SELECT VERSION(),@@version_compile_machine,@@global.event_scheduler;'),roles={'ordinary':ordinary.id,'privileged':root.id,'reader':reader.id,'holder':holder.id},fixture_state=state())
# E01
ordinary.sql('START TRANSACTION; UPDATE cycling_platform_raw.be_state SET v=20 WHERE id=1; UPDATE cycling_platform_gold.be_state SET v=20 WHERE id=1;')
t=time.monotonic(); ac=acquire(); initial=state(); continued=ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=21 WHERE id=1;'); commit=ordinary.sql('COMMIT;'); during=state(); release(); aftercommit=ordinary.sql('COMMIT;')
record('E01',acquire=ac,seconds=round(time.monotonic()-t,3),visible=initial,continued_dml=continued,commit_during=commit,during=during,commit_after=aftercommit,after=state())
# reset
ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=10; UPDATE cycling_platform_gold.be_state SET v=10;'); acquire()
for name,s,sqls in [('E02',ordinary,['INSERT INTO cycling_platform_raw.be_state VALUES(2,99);','UPDATE cycling_platform_raw.be_state SET v=99 WHERE id=1;','DELETE FROM cycling_platform_raw.be_state WHERE id=1;']),('E03',root,['UPDATE cycling_platform_gold.be_state SET v=99 WHERE id=1;'])]:
 results=[]
 for sql in sqls:
  m=s.start(sql); seen=waitstate(s); results.append(dict(sql=sql,wait=seen,result=s.finish(m)))
 record(name,operations=results,visible=state())
# E04
sqls=['CREATE TABLE cycling_platform_raw.be_new(id INT);','ALTER TABLE cycling_platform_raw.be_state ADD COLUMN extra INT;','DROP TABLE cycling_platform_raw.be_nontransactional;','RENAME TABLE cycling_platform_raw.be_state TO cycling_platform_raw.be_renamed;','TRUNCATE TABLE cycling_platform_raw.be_state;','CREATE OR REPLACE VIEW cycling_platform_admin.be_view AS SELECT 99 AS changed;','DROP PROCEDURE cycling_platform_raw.be_proc;','DROP TRIGGER cycling_platform_silver.be_trigger;']
results=[]
for sql in sqls:
 m=ordinary.start(sql); seen=waitstate(ordinary);results.append(dict(sql=sql,wait=seen,result=ordinary.finish(m,6)))
record('E04',operations=results,definitions=q("SELECT TABLE_SCHEMA,TABLE_NAME,TABLE_TYPE FROM information_schema.TABLES WHERE TABLE_NAME IN ('be_state','be_view','be_nontransactional') ORDER BY 1,2;"),routine=q('SHOW CREATE PROCEDURE cycling_platform_raw.be_proc;'),trigger=q("SELECT TRIGGER_NAME,ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_NAME='be_trigger';"))
# proxy for actual local client, Docker-internal TCP only
pwd=run(D+['exec',SOURCE,'sh','-c','printf %s "$MARIADB_PASSWORD"']).stdout
sockpath=str(P/'relay.sock'); listener=socket.socket(socket.AF_UNIX);listener.bind(sockpath);os.chmod(sockpath,0o600);listener.listen(8)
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
record('client',version=run([client,'--no-defaults','--version']).stdout.strip(),options=[x for x in base if not x.startswith('--socket')],defaults='--no-defaults; synthetic password only via child MYSQL_PWD',transport='private Mac Unix socket -> docker exec -> disposable source loopback TCP; no published port')
def dump(x,file):
 env=dict(ENV,MYSQL_PWD=pwd)
 return sp.Popen(base+['cycling_platform_'+x],env=env,stdout=open(file,'wb'),stderr=open(str(file)+'.stderr','wb'))
cap=P/'capture';cap.mkdir();prefix='2026-12-06_120000'; timings={}
metadata=q("SELECT migration_version,migration_checksum FROM cycling_platform_admin.schema_migration;")+q("SELECT SCHEMA_NAME,DEFAULT_CHARACTER_SET_NAME,DEFAULT_COLLATION_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME LIKE 'cycling_platform_%' ORDER BY 1;")
for x in schemas:
 f=cap/(prefix+'_cycling_platform_'+x+'.sql');t=time.monotonic();p=dump(x,f);rc=p.wait(timeout=25);assert rc==0,(x,f.with_suffix('.sql.stderr').read_text());timings[x]=round(time.monotonic()-t,3)
 with open(f,'rb') as a,gzip.open(str(f)+'.gz','wb') as b:b.write(a.read())
record('E05_capture',holder_id=holder.id,holder_confirmation=holder.sql('SELECT CONNECTION_ID();'),seconds=timings,state=state(),metadata=metadata)
# E06 queued DDL and read
ordinary.sql('SET SESSION lock_wait_timeout=5;');m=ordinary.start('ALTER TABLE cycling_platform_raw.be_state ADD COLUMN queued INT;');seen=waitstate(ordinary)
r=Session();rm=r.start('SELECT v FROM cycling_platform_raw.be_state;');rseen=waitstate(r);rout=r.finish(rm);ddl=ordinary.finish(m)
record('E06',queued_ddl_wait=seen,read_wait=rseen,read_result=rout,ddl_result=ddl,metadata=q('SHOW CREATE TABLE cycling_platform_raw.be_state;'));r.close();ordinary.sql('SET SESSION lock_wait_timeout=2;')
record('E08',release=release(),write=ordinary.sql('UPDATE cycling_platform_admin.be_state SET v=11 WHERE id=1;'),visible=state());ordinary.sql('UPDATE cycling_platform_admin.be_state SET v=10;')
# E07 capture with deterministic relay pause during third dump
acquire();bad=P/'interrupted';bad.mkdir();valid=True
for x in ['admin','raw']:
 p=dump(x,bad/(x+'.sql'));assert p.wait(timeout=20)==0
pausefile=bad/'reference.sql';p=dump('reference',pausefile)
assert pauseevent.wait(15),'third dump did not reach deterministic data pause'
record('E07_pause',third_dump_bytes=pausefile.stat().st_size,third_dump_running=p.poll() is None,holder_id=holder.id)
kill=root.sql('KILL CONNECTION '+holder.id+';');valid=False
write=ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=77 WHERE id=1; UPDATE cycling_platform_gold.be_state SET v=77 WHERE id=1;');resumeevent.set();thirdrc=p.wait(timeout=20);rest=[]
for x in ['silver','gold']:
 pr=dump(x,bad/(x+'.sql'));rest.append([x,pr.wait(timeout=20)])
holder=Session('root');acquire();accepted=valid and thirdrc==0;release()
record('E07',kill=kill,writer_after_loss=write,third_exit=thirdrc,remaining_dumps=rest,reacquired_holder=holder.id,promotion='REFUSED' if not accepted else 'ACCEPTED',reason='sticky experimental validity flag false after KILL; reacquisition cannot reset',state=state())
ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=10; UPDATE cycling_platform_gold.be_state SET v=10;')
# E09 disposable event variant
root.sql('SET GLOBAL event_scheduler=ON; CREATE EVENT cycling_platform_admin.be_event ON SCHEDULE EVERY 1 SECOND DO UPDATE cycling_platform_admin.be_state SET v=v+1 WHERE id=1;')
# synchronize first event effect
end=time.monotonic()+8
while time.monotonic()<end:
 if int(q('SELECT v FROM cycling_platform_admin.be_state;')[0])>10:break
 time.sleep(.05)
acquire();before=q('SELECT v FROM cycling_platform_admin.be_state;');end=time.monotonic()+8;eventwait=[]
while time.monotonic()<end:
 eventwait=root.sql("SELECT USER,STATE FROM information_schema.PROCESSLIST WHERE USER='event_scheduler' AND STATE LIKE '%lock%';")
 if eventwait:break
 time.sleep(.05)
during=q('SELECT v FROM cycling_platform_admin.be_state;');release();end=time.monotonic()+8
while time.monotonic()<end:
 after=q('SELECT v FROM cycling_platform_admin.be_state;')
 if after!=during:break
 time.sleep(.05)
root.sql('DROP EVENT cycling_platform_admin.be_event; SET GLOBAL event_scheduler=OFF;')
record('E09',before=before,event_wait=eventwait,during=during,after_release=after,reset=q('SELECT @@global.event_scheduler;'))
# E10 BACKUP STAGE
stage=holder.sql('BACKUP STAGE START; BACKUP STAGE BLOCK_COMMIT;');dml=ordinary.sql('START TRANSACTION; UPDATE cycling_platform_raw.be_state SET v=44 WHERE id=1;');commit=ordinary.sql('COMMIT;');visible=q('SELECT v FROM cycling_platform_raw.be_state;');endstage=holder.sql('BACKUP STAGE END;');ordinary.sql('ROLLBACK;')
record('E10_backup_stage',acquire=stage,transactional_dml=dml,commit=commit,visible=visible,release=endstage)
root.sql('SET GLOBAL read_only=ON;');ro=ordinary.sql('UPDATE cycling_platform_raw.be_state SET v=55 WHERE id=1;');priv=root.sql('UPDATE cycling_platform_raw.be_state SET v=66 WHERE id=1;');root.sql('SET GLOBAL read_only=OFF;')
record('E10_read_only',ordinary=ro,privileged=priv,visible=q('SELECT v FROM cycling_platform_raw.be_state;'),reset=q('SELECT @@global.read_only;'))
# restore exact captured files using DB4A
sums=''.join(hashlib.sha256(f.read_bytes()).hexdigest()+'  '+f.name+'\n' for f in sorted(cap.glob('*.sql.gz')));(cap/'SHA256SUMS').write_text(sums)
t=time.monotonic();cmd=['bash','/Users/tim/Documents/Cycling/cycling-infrastructure/scripts/restore_platform_database.sh','--confirm-empty-target','--db2-project','db2-be1b2','--manifest',str(cap/'SHA256SUMS'),str(cap/prefix)];rr=run(cmd,timeout=90);(P/'restore.log').write_text(rr.stdout+rr.stderr)
record('E05_restore',exit=rr.returncode,seconds=round(time.monotonic()-t,3),output=rr.stdout[-2000:],error=rr.stderr[-1200:])
if rr.returncode==0:
 restored=Session(target=TARGET)
 checks=restored.sql('SELECT '+','.join('(SELECT v FROM cycling_platform_'+x+'.be_state WHERE id=1)' for x in schemas)+'; SELECT * FROM cycling_platform_admin.be_view; CALL cycling_platform_raw.be_proc(); SELECT * FROM cycling_platform_raw.be_nontransactional; SELECT * FROM cycling_platform_admin.schema_migration; SELECT TRIGGER_NAME,DEFINER,ACTION_STATEMENT FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA=\'cycling_platform_silver\';')
 record('E05_verification',checks=checks,trigger_function=restored.sql('INSERT INTO cycling_platform_silver.be_state VALUES(2,10); SELECT * FROM cycling_platform_silver.be_audit;'))
for s in sessions:s.close()
listener.close()
for p in proxies:
 if p.poll() is None:p.kill()
record('cleanup_sessions',status='all experimental client sessions closed; event_scheduler OFF; read_only OFF')
