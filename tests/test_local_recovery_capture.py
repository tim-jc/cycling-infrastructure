#!/usr/bin/env python3
"""L2 synthetic qualification. Explicit fresh DB.2 environment only."""
import importlib.util,json,os,pathlib,shutil,socket,subprocess,sys,time,unittest,signal
from unittest import mock
ROOT=pathlib.Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'scripts'))
import local_recovery_capture as l
import maintenance_capture as m
PROJECT=os.environ.get('M1_TEST_PROJECT','');OUT=pathlib.Path(os.environ.get('M1_TEST_OUTPUT','/nonexistent'))
spec=importlib.util.spec_from_file_location('original_tests',ROOT/'tests/test_maintenance_capture.py');original=importlib.util.module_from_spec(spec);spec.loader.exec_module(original)
class RecoveryInvocationTests(unittest.TestCase):
 def test_deployment_python_flags_reach_real_verifier(self):
  import shlex
  lines=(ROOT/'scripts/deploy_platform.sh').read_text().splitlines()
  command=next(shlex.split(line.strip()) for line in lines if '"$SCRIPT_DIR/local_recovery_capture.py" verify' in line)
  self.assertEqual(command[:2],['python3','-EBs'])
  command[2]=str(ROOT/'scripts/local_recovery_capture.py')
  with l.tempfile.TemporaryDirectory() as tmp:
   out=pathlib.Path(tmp)/'package';out.mkdir();command[4]=str(out)
   # Minimal synthetic verifier fixture, not an acquisition or recovery point.
   state={'phase':'COMPLETE','capture_validity':'ATTESTED','package':'SEALED','resolution':'RESOLVED','release':'RELEASED','capture_id':'synthetic-invocation-test'}
   (out/'state.json').write_text(json.dumps(state))
   package={'capture_id':state['capture_id'],'files':[{'file':'state.json','bytes':(out/'state.json').stat().st_size,'sha256':m.file_hash(out/'state.json')}]}
   (out/'package.json').write_text(json.dumps(package))
   (out/'PACKAGE-SHA256SUMS').write_text(''.join(m.file_hash(out/name)+'  '+name+'\n' for name in ['state.json','package.json']))
   receipt={'worker_exit':0,'capture_id':state['capture_id'],'package_sha256':m.file_hash(out/'package.json'),'state_sha256':m.file_hash(out/'state.json')}
   (out/'execution.json').write_text(json.dumps(receipt))
   r=subprocess.run(command,cwd=tmp,env=l.ENV,capture_output=True,text=True,timeout=10)
   self.assertEqual(r.returncode,0,r.stderr);self.assertEqual(r.stdout.strip(),'L2_PACKAGE_VERIFIED')
   (out/'state.json').write_text(json.dumps(dict(state,phase='FAILED')))
   r=subprocess.run(command,cwd=tmp,env=l.ENV,capture_output=True,text=True,timeout=10)
   self.assertNotEqual(r.returncode,0);self.assertIn('L2_REFUSED: acquisition incomplete/invalid',r.stderr);self.assertNotIn('ModuleNotFoundError',r.stderr)

class ImageFamilyTests(unittest.TestCase):
 image='sha256:'+'a'*64
 def evidence(self,**changes):
  row={'Id':self.image,'Os':'linux','Architecture':'arm64','RepoDigests':['mariadb@sha256:'+'b'*64]};row.update(changes);return row
 def validate(self,reference,row):
  with mock.patch.object(l,'invoke',return_value=json.dumps(row).encode()) as inspected:
   l.validate_database_image(['docker','--host','unix:///synthetic.sock'],reference,self.image)
   self.assertIn(self.image,inspected.call_args.args[0])
 def test_tagged_reference_preserved(self):
  for ref in ['mariadb:11','mariadb:11.8.8@sha256:'+'b'*64]:
   with self.subTest(reference=ref):self.validate(ref,self.evidence(RepoDigests=None))
 def test_immutable_official_provenance(self):
  for repository in ['mariadb','docker.io/library/mariadb']:
   with self.subTest(repository=repository):self.validate(self.image,self.evidence(RepoDigests=[repository+'@sha256:'+'b'*64]))
 def test_immutable_unrelated_or_missing_provenance_refused(self):
  for digests in [None,[],['redis@sha256:'+'b'*64],['private.example/mariadb@sha256:'+'b'*64],['mariadb:11'],['mariadb@sha256:bad'],[None]]:
   with self.subTest(digests=digests),self.assertRaises(m.CaptureError):self.validate(self.image,self.evidence(RepoDigests=digests))
  row=self.evidence();del row['RepoDigests']
  with self.assertRaises(m.CaptureError):self.validate(self.image,row)
 def test_missing_mismatched_identity_or_architecture_refused(self):
  for key,value in [('Id','sha256:'+'c'*64),('Os','windows'),('Architecture','amd64')]:
   for missing in [False,True]:
    row=self.evidence();row.pop(key) if missing else row.update({key:value})
    with self.subTest(key=key,missing=missing),self.assertRaises(m.CaptureError):self.validate(self.image,row)
 def test_reference_mismatch_refused_before_inspection(self):
  for ref in ['sha256:'+'c'*64,'redis:latest','',None]:
   with self.subTest(reference=ref),mock.patch.object(l,'invoke',side_effect=AssertionError('must refuse before Docker access')),self.assertRaises(m.CaptureError):
    l.validate_database_image([],ref,self.image)
 def test_existing_source_guards_preserved(self):
  endpoint='unix:///synthetic.sock';host=socket.gethostname().split('.')[0];container='d'*64
  good={'Id':container,'Image':self.image,'State':{'Health':{'Status':'healthy'}},'Config':{'Image':self.image,'Labels':{'org.cycling.db-assurance':'db2'}},'HostConfig':{'PortBindings':{}},'NetworkSettings':{'Networks':{'synthetic':{}}}}
  def construct(changes=None,facts='11.8.8-MariaDB\taarch64'):
   row=json.loads(json.dumps(good))
   if changes:changes(row)
   def invoke(args,**kwargs):
    if 'context' in args:return (endpoint+'\n').encode()
    if 'image' in args:return json.dumps(self.evidence()).encode()
    if 'network' in args:return b'[{"Internal":true}]'
    return json.dumps(row).encode()
   def call(source,action,*args,**kwargs):return {'epoch':'123','sessions':'','preflight':facts}[action]
   with mock.patch.object(l,'invoke',side_effect=invoke),mock.patch.object(l.LocalSource,'call',call):
    return l.LocalSource('synthetic',endpoint,host,container,self.image,'e'*32,10,True)
  self.assertEqual(construct().identity['database_image'],self.image)
  cases=[lambda r:r.update(Id='f'*64),lambda r:r.update(Image='sha256:'+'f'*64),lambda r:r['State']['Health'].update(Status='unhealthy'),lambda r:r['Config']['Labels'].clear(),lambda r:r['HostConfig'].update(PortBindings={'3306/tcp':[]})]
  for n,change in enumerate(cases):
   with self.subTest(case=n),self.assertRaises(m.CaptureError):construct(change)
  for facts in ['11.7.0-MariaDB\taarch64','11.8.8-MariaDB\tx86_64']:
   with self.subTest(facts=facts),self.assertRaises(m.CaptureError):construct(facts=facts)

@unittest.skipUnless(PROJECT.startswith('db2-m1') and OUT.is_dir(),'explicit local Docker evidence directory required')
class ImageFamilyDockerTests(unittest.TestCase):
 def test_real_tagged_immutable_and_unrelated_images(self):
  docker=['docker','--context','desktop-linux'];endpoint='unix://'+str(pathlib.Path.home()/'.docker/run/docker.sock')
  self.assertEqual(l.invoke(docker+['context','inspect','desktop-linux','--format','{{.Endpoints.docker.Host}}']).decode().strip(),endpoint)
  docker=['docker','--host',endpoint];image=l.invoke(docker+['image','inspect',m.IMAGE,'--format','{{.Id}}']).decode().strip();containers=[];unrelated=None;results=[]
  context=OUT/'unrelated-image';context.mkdir();scope=__import__('uuid').uuid4().hex
  (context/'Dockerfile').write_text('FROM scratch\nLABEL org.cycling.ob-c01='+scope+'\nCMD ["/synthetic-never-started"]\n')
  try:
   unrelated=l.invoke(docker+['build','--network=none','--platform=linux/arm64','--quiet',str(context)],timeout=90).decode().strip()
   for name,ref,expected,accepted in [('tagged','mariadb:11.8.8',image,True),('immutable',image,image,True),('unrelated',unrelated,unrelated,False)]:
    cid=l.invoke(docker+['create','--name',PROJECT+'-'+name,'--network','none','--pull','never',ref]).decode().strip();containers.append(cid)
    fields='{'+ '"Image":{{json .Image}},"Reference":{{json .Config.Image}},"State":{{json .State.Status}}'+'}'
    row=json.loads(l.invoke(docker+['inspect','--format',fields,cid]));self.assertEqual(row['Image'],expected);self.assertEqual(row['State'],'created')
    if accepted:l.validate_database_image(docker,row['Reference'],expected)
    else:
     with self.assertRaisesRegex(m.CaptureError,'provenance'):l.validate_database_image(docker,row['Reference'],expected)
    results.append({'case':name,'accepted':accepted,'container_image':row['Image'],'configured_reference':row['Reference'],'state':'created; never started'})
  finally:
   for cid in containers:l.invoke(docker+['rm',cid])
   if unrelated:l.invoke(docker+['image','rm',unrelated])
  (OUT/'docker-image-validation.json').write_text(json.dumps({'cases':results,'owned_inert_containers_removed':True,'owned_unrelated_image_removed':True,'database_or_acquisition_execution':False},indent=2))

@unittest.skipUnless(PROJECT.startswith('db2-m1') and OUT.is_dir(),'explicit disposable environment required')
class LocalTests(unittest.TestCase):
 @classmethod
 def setUpClass(cls):
  original.Integration.setUpClass();cls.old=original.Integration;cls.container=cls.old.source.container;cls.docker=cls.old.source.docker;cls.dbimage=m.IMAGE;cls.endpoint='unix://'+str(pathlib.Path.home()/'.docker/run/docker.sock');cls.results=[]
  ddl="""CREATE TABLE cycling_platform_admin.schema_migration(migration_version VARCHAR(64) PRIMARY KEY,migration_filename VARCHAR(255),migration_checksum CHAR(64),applied_at DATETIME);
CREATE TABLE cycling_platform_admin.data_source(source_id INT PRIMARY KEY,source_name VARCHAR(50),is_active BOOLEAN);
INSERT INTO cycling_platform_admin.data_source VALUES(1,'synthetic',1);
CREATE TABLE cycling_platform_raw.activities(activity_id BIGINT PRIMARY KEY,source_id INT,run_id BIGINT,raw_payload JSON); INSERT INTO cycling_platform_raw.activities VALUES(1,1,42,'{"synthetic":true}');
CREATE TABLE cycling_platform_silver.activity_identity(activity_key BIGINT PRIMARY KEY,identity_status VARCHAR(20),identity_origin VARCHAR(30));INSERT INTO cycling_platform_silver.activity_identity VALUES(1,'ACTIVE','SOURCE_ALLOCATION');
CREATE TABLE cycling_platform_silver.activity_source_map(source_id INT,source_activity_id VARBINARY(255),activity_key BIGINT,PRIMARY KEY(source_id,source_activity_id));INSERT INTO cycling_platform_silver.activity_source_map VALUES(1,'1',1);
CREATE TABLE cycling_platform_gold.activity_best_efforts(activity_id BIGINT,metric_name VARCHAR(20),duration_seconds INT,peak_value DOUBLE,sample_count INT,calculation_version VARCHAR(50),PRIMARY KEY(activity_id,metric_name,duration_seconds));INSERT INTO cycling_platform_gold.activity_best_efforts VALUES(1,'power',60,250.5,60,'synthetic-v1');
CREATE TABLE cycling_platform_reference.planned_events(planned_event_id BIGINT PRIMARY KEY,event_key VARCHAR(100));INSERT INTO cycling_platform_reference.planned_events VALUES(1,'synthetic');"""
  cls.old.sql(ddl)
  cls.repo=OUT/'application';(cls.repo/'R').mkdir(parents=True);(cls.repo/'sql/migrations').mkdir(parents=True)
  (cls.repo/'R/probe.R').write_text('# synthetic read-only application\n');(cls.repo/'run_daily_platform.R').write_text('stop("synthetic inert image")\n');(cls.repo/'sql/migrations/001_fixture.sql').write_text('SELECT 1;\n')
  for cmd in [['git','init',str(cls.repo)],['git','-C',str(cls.repo),'add','.'],['git','-C',str(cls.repo),'-c','user.name=L2 synthetic','-c','user.email=l2@invalid','commit','-m','synthetic fixture']]:l.invoke(cmd)
  cls.revision=l.invoke(['git','-C',str(cls.repo),'rev-parse','HEAD']).decode().strip();checksum=m.file_hash(cls.repo/'sql/migrations/001_fixture.sql')
  cls.old.sql("INSERT INTO cycling_platform_admin.schema_migration VALUES('001','001_fixture.sql','"+checksum+"','2026-12-07 00:00:00');")
  (cls.repo/'Dockerfile').write_text('FROM mariadb:11.8.8\nWORKDIR /opt/cycling-platform\nCOPY R ./R\nCOPY run_daily_platform.R ./run_daily_platform.R\n')
  l.invoke(cls.docker+['build','--network=none','-t',PROJECT+'-application:synthetic',str(cls.repo)],timeout=90)
  cls.app=l.invoke(cls.docker+['image','inspect',PROJECT+'-application:synthetic','--format','{{.Id}}']).decode().strip()
  cls.prep={'owner':'synthetic-owner','authority':'L2 synthetic qualification','maintenance_entered_utc':'2026-12-07T00:00:00Z','schedules_suspended':True,'drainage_verified':True,'custody_acknowledged':True,'nonsecret_configuration':{'configuration_revision':cls.revision}}
  (OUT/'preparation.json').write_text(json.dumps(cls.prep));(OUT/'identities.json').write_text(json.dumps({'container':cls.container,'app':cls.app,'db':cls.dbimage,'revision':cls.revision,'endpoint':cls.endpoint}))
 def source(self,lifetime=30):return l.LocalSource('desktop-linux',self.endpoint,socket.gethostname().split('.')[0],self.container,self.dbimage,__import__('uuid').uuid4().hex,lifetime,True)
 def capture(self,name,**kw):
  s=self.source(40);c=l.Acquisition(s,OUT/name,self.prep,self.app,str(self.repo),self.revision,'2026-12-07_150000',acquire=2,capture=20,cancel=4,reserve=1,**kw);return c
 def record(self,name,c,result):
  self.results.append({'case':name,'result':result,'state':c.state});(OUT/'results.json').write_text(json.dumps(self.results,indent=2))
 def command(self,out):return [sys.executable,str(ROOT/'scripts/local_recovery_capture.py'),'capture',str(out),'--context','desktop-linux','--endpoint',self.endpoint,'--host',socket.gethostname().split('.')[0],'--container',self.container,'--database-image',self.dbimage,'--platform-image',self.app,'--platform-repo',str(self.repo),'--revision',self.revision,'--prefix','2026-12-07_150000','--preparation',str(OUT/'preparation.json'),'--synthetic','--acquire-seconds','2','--capture-seconds','8','--cancel-seconds','4','--reserve-bytes','1']
 def test_01_success_restore_copy(self):
  out=OUT/'success';t=time.monotonic();r=subprocess.run(self.command(out),env=l.ENV,capture_output=True,timeout=180);(OUT/'capture.log').write_bytes(r.stdout+r.stderr);self.assertEqual(r.returncode,0,(r.stdout+r.stderr).decode())
  state=l.verify(out);self.record('success',type('C',(),{'state':state})(),{'seconds':time.monotonic()-t})
  restore=subprocess.run(['bash',str(ROOT/'scripts/restore_platform_database.sh'),'--confirm-empty-target','--db2-project',PROJECT,'--manifest',str(out/'SHA256SUMS'),str(out/'2026-12-07_150000')],env=l.ENV,capture_output=True,timeout=90);(OUT/'restore.log').write_bytes(restore.stdout+restore.stderr);self.assertEqual(restore.returncode,0,restore.stderr.decode())
  restored=PROJECT+'-restore-1';s=self.source();s.container=restored
  recovered=l.metadata(s.call('metadata'));source=json.loads((out/'protected-metadata.json').read_text());self.assertEqual(recovered,source)
  self.assertEqual(self.old.sql('SELECT * FROM cycling_platform_admin.m1_view;',restored),'1\t10\t10');self.assertEqual(self.old.sql('CALL cycling_platform_raw.m1_proc();',restored),'10');self.assertEqual(self.old.sql('SELECT * FROM cycling_platform_raw.m1_aria;',restored),'1\t10')
  (OUT/'restore-verification.json').write_text(json.dumps({'metadata_equal':True,'native_view':True,'native_routine':True,'aria':True,'bootstrap':False}))
  copy=OUT/'transfer-copy';shutil.copytree(out,copy);l.verify(copy)
  f=next(copy.glob('*.sql.gz'))
  with f.open('ab') as stream:stream.write(b'corrupt')
  with self.assertRaises(m.CaptureError):l.verify(copy)
  # Load native exports without starting images; inspect configuration identity.
  for name in ['platform','mariadb']:
   output=l.invoke(self.docker+['load','-i',str(out/(name+'-image.tar'))],timeout=90);(OUT/(name+'-load.log')).write_bytes(output)
   expected=json.loads((out/'acquisition.json').read_text())['images'][name]
   info=json.loads(l.invoke(self.docker+['image','inspect',expected['selected_image']]))[0];self.assertEqual(info['RootFS']['Layers'],expected['rootfs_diff_ids'])
 def test_02_failure_modes(self):
  real=m.stream
  for name in ['holder-loss','dump','compressor','disk','persistence','deadline']:
   c=self.capture('fault-'+name)
   def wrapper(source,holder,identity,db,path,deadline,fault=None,checkpoint=None):
    if name=='holder-loss':holder.close();raise m.CaptureError('actual holder termination')
    if name=='dump':
     def cancel_dump(src,gzip,count):source.call('cancel',identity,db)
     return real(source,holder,identity,db,path,deadline,checkpoint=cancel_dump)
    if name=='compressor':
     def stopped(src,gzip,count):gzip.kill()
     return real(source,holder,identity,db,path,deadline,checkpoint=stopped)
    if name=='disk':raise OSError(28,'injected ENOSPC')
    if name=='persistence':
     with mock.patch.object(m.os,'fsync',side_effect=OSError('injected fsync failure')):c.persist()
    if name=='deadline':
     def stall(src,gzip,count):os.kill(gzip.pid,signal.SIGSTOP)
     return real(source,holder,identity,db,path,time.monotonic()+.3,checkpoint=stall)
   start=c.source.start
   with mock.patch.object(m,'stream',side_effect=wrapper):ok=c.run()
   self.assertFalse(ok,c.state);self.assertNotEqual(c.state['package'],'SEALED');self.assertEqual(c.state['resolution'],'RESOLVED',c.state);self.record(name,c,False)
 def test_03_acquire_deadline_unrelated(self):
  blocker=m.Holder(self.old.source);blocker.query('LOCK TABLES cycling_platform_raw.m1_state WRITE;',3)
  try:
   c=self.capture('acquire-deadline');c.acquire_seconds=.2;start=time.monotonic();self.assertFalse(c.run());self.assertLess(time.monotonic()-start,15);self.assertEqual(blocker.query('SELECT CONNECTION_ID();',3),[blocker.connection]);self.record('acquire-deadline-unrelated-preserved',c,False)
  finally:blocker.query('UNLOCK TABLES;',3);blocker.close()
 def test_04_image_metadata_mismatch(self):
  c=self.capture('image-mismatch');c.app=self.dbimage;self.assertFalse(c.run());self.record('image-mismatch',c,False)
  self.old.sql("UPDATE cycling_platform_admin.schema_migration SET migration_checksum=REPEAT('b',64);")
  try:
   c=self.capture('metadata-mismatch');self.assertFalse(c.run());self.assertEqual(c.state['capture_validity'],'INVALID');self.record('metadata-mismatch',c,False)
  finally:self.old.sql("UPDATE cycling_platform_admin.schema_migration SET migration_checksum='"+m.file_hash(self.repo/'sql/migrations/001_fixture.sql')+"';")
  self.old.sql("CREATE DEFINER=`cycling`@`%` EVENT cycling_platform_raw.l2_event ON SCHEDULE EVERY 1 DAY DO SELECT 1;")
  try:
   c=self.capture('event-refusal');self.assertFalse(c.run());self.record('event-refusal',c,False)
  finally:self.old.sql('DROP EVENT cycling_platform_raw.l2_event;')
 def test_05_actual_controller_kill_bounded_cleanup(self):
  out=OUT/'killed';log=(OUT/'killed.log').open('wb');p=subprocess.Popen(self.command(out),env=l.ENV,stdout=log,stderr=subprocess.STDOUT);log.close()
  deadline=time.monotonic()+30
  while time.monotonic()<deadline:
   f=out/'state.json'
   if f.exists():
    state=json.loads(f.read_text())
    if state.get('phase')=='CAPTURING' and state.get('current')=='cycling_platform_reference':
     resource='/tmp/l2-'+state['capture_id']+'-cycling_platform_reference.pid'
     ready=subprocess.run(self.docker+['exec',self.container,'test','-s',resource],env=l.ENV,capture_output=True,timeout=3)
     if ready.returncode==0:break
   if p.poll() is not None:self.fail('controller ended before interruption')
   time.sleep(.01)
  else:p.kill();self.fail('capture checkpoint not observed')
  # Kill the actual worker, not an injected exception; supervisor must reject.
  # Supervisor child PID discovered from ps on Mac without inspecting credentials.
  child=l.invoke(['pgrep','-P',str(p.pid)]).decode().strip();os.kill(int(child),9);p.wait(timeout=15);self.assertNotEqual(p.returncode,0)
  with self.assertRaises(Exception):l.verify(out)
  r=subprocess.run(self.command(out),env=l.ENV,capture_output=True,timeout=10);self.assertNotEqual(r.returncode,0)
  args=self.command(out);args[2]='cleanup'
  # Wait for the bounded native lifetime and then perform explicit owner cleanup.
  time.sleep(16)
  r=subprocess.run(args,env=l.ENV,capture_output=True,timeout=30);(OUT/'cleanup.log').write_bytes(r.stdout+r.stderr);self.assertEqual(r.returncode,0,(r.stdout+r.stderr).decode())
  state=json.loads((out/'state.json').read_text());self.assertEqual(state['capture_validity'],'INVALID');self.assertEqual(state['resolution'],'RESOLVED');self.record('actual-SIGKILL-owner-cleanup',type('C',(),{'state':state})(),False)
 def test_06_native_lifetime_and_unrelated_preservation(self):
  unrelated=m.Holder(self.old.source)
  try:
   s=self.source(lifetime=2);start=time.monotonic();worker=s.start('dump',s.scope,'cycling_platform_reference')
   # Deliberately leave source stdout unread: real native backpressure.
   time.sleep(4)
   out,err=worker.communicate(timeout=4)
   self.assertNotEqual(worker.returncode,0)
   self.assertLess(time.monotonic()-start,9)
   self.assertTrue(s.resolved())
   self.assertEqual(unrelated.query('SELECT CONNECTION_ID();',3),[unrelated.connection])
   (OUT/'native-lifetime.json').write_text(json.dumps({'seconds':time.monotonic()-start,'native_exit':worker.returncode,'resolved':True,'unrelated_preserved':True,'read_bytes':len(out)}))
  finally:unrelated.close()
 def test_07_unlaunched_registration_refuses_resolution(self):
  s=self.source();s.call('register','cycling_platform_reference')
  self.assertFalse(s.resolved())
  with self.assertRaises(m.CaptureError):s.call('cancel',s.scope,'cycling_platform_reference')
  (OUT/'registered-unlaunched.json').write_text(json.dumps({'scope':s.scope,'resolved':False,'accepted':False,'disposition':'retain ambiguity; scoped DB.2 teardown only'}))
 def test_08_package_guard_refusals(self):
  original=OUT/'success';copy=OUT/'guard-copy';shutil.copytree(original,copy)
  cases=[]
  link=copy/'unexpected-link';link.symlink_to(OUT/'no-such-target',target_is_directory=True)
  with self.assertRaisesRegex(m.CaptureError,'symlink'):l.verify(copy)
  link.unlink();cases.append('directory symlink')
  for name in ['package.json','execution.json']:
   f=copy/name;f.unlink();f.symlink_to(original/name)
   with self.assertRaisesRegex(m.CaptureError,'symlink'):l.verify(copy)
   f.unlink();shutil.copyfile(original/name,f);cases.append(name+' symlink')
  (copy/'unexpected.txt').write_text('not a package member')
  with self.assertRaisesRegex(m.CaptureError,'membership'):l.verify(copy)
  (copy/'unexpected.txt').unlink();cases.append('extra member')
  sums=copy/'PACKAGE-SHA256SUMS';sums.write_text(''.join(sums.read_text().splitlines(keepends=True)[1:]))
  with self.assertRaisesRegex(m.CaptureError,'incomplete'):l.verify(copy)
  shutil.copyfile(original/'PACKAGE-SHA256SUMS',sums);cases.append('missing checksum entry')
  receipt=json.loads((copy/'execution.json').read_text());receipt['worker_exit']=1;(copy/'execution.json').write_text(json.dumps(receipt))
  with self.assertRaises(m.CaptureError):l.verify(copy)
  shutil.copyfile(original/'execution.json',copy/'execution.json');cases.append('failed execution receipt')
  with mock.patch.object(l,'invoke',side_effect=AssertionError('No Docker or network call permitted')):
   with self.assertRaises(m.CaptureError):l.LocalSource('unused','tcp://remote.invalid:2375',socket.gethostname().split('.')[0],self.container,self.dbimage,'a'*32,10,True)
  cases.append('remote endpoint before any Docker access')
  l.verify(original);l.verify(copy)
  (OUT/'package-guard-refusals.json').write_text(json.dumps({'refusals':cases,'original_still_verified':True}))
 def test_09_application_root_correspondence(self):
  results=[]
  def match(image,name):
   out=OUT/('matching-'+name);out.mkdir()
   scope=__import__('uuid').uuid4().hex
   try:return l.app_material(self.docker,image,str(self.repo),self.revision,out,scope)
   finally:
    self.assertEqual(l.invoke(self.docker+['ps','-aq','--filter','label=org.cycling.local-recovery='+scope]).strip(),b'','inert comparison container not removed')
  matched=match(self.app,'exact')
  self.assertEqual(matched['revision'],self.revision)
  self.assertEqual(matched['checked_code']['R/probe.R'],m.file_hash(self.repo/'R/probe.R'))
  results.append({'case':'exact-revision-production-root','accepted':True,'revision':self.revision})
  for name in ['changed-content','missing-entrypoint','legacy-root']:
   context=OUT/('image-'+name);context.mkdir();shutil.copytree(self.repo/'R',context/'R');shutil.copyfile(self.repo/'run_daily_platform.R',context/'run_daily_platform.R')
   if name=='changed-content':(context/'R/probe.R').write_text('# mismatched synthetic application\n')
   root='/app' if name=='legacy-root' else '/opt/cycling-platform'
   dockerfile='FROM mariadb:11.8.8\nWORKDIR '+root+'\nCOPY R ./R\n'
   if name!='missing-entrypoint':dockerfile+='COPY run_daily_platform.R ./run_daily_platform.R\n'
   (context/'Dockerfile').write_text(dockerfile);tag=PROJECT+'-'+name+':synthetic'
   try:
    l.invoke(self.docker+['build','--network=none','-t',tag,str(context)],timeout=90)
    image=l.invoke(self.docker+['image','inspect',tag,'--format','{{.Id}}']).decode().strip()
    with self.assertRaises(m.CaptureError) as failure:match(image,name)
    message=str(failure.exception)
    self.assertIn('application/image mismatch' if name=='changed-content' else 'local command failed: docker',message)
    results.append({'case':name,'accepted':False,'image':image,'reason':message})
   finally:l.invoke(self.docker+['image','rm',tag])
  (OUT/'application-root-results.json').write_text(json.dumps({'application_root':l.APPLICATION_ROOT,'cases':results,'inert_containers_removed':True},indent=2))
if __name__=='__main__':unittest.main(verbosity=2,failfast=True)
