#!/usr/bin/env python3
"""One owner-supervised local acquisition. No production discovery or resume."""
import argparse,hashlib,json,os,pathlib,re,shlex,shutil,socket,subprocess,sys,tarfile,tempfile,time,uuid
import maintenance_capture as m
P=pathlib.Path(__file__).resolve().parent
ADAPTER=(P/'local_recovery_source.sh').read_text()
SQL=(P/'local_recovery_metadata.sql').read_text()
APPLICATION_ROOT='/opt/cycling-platform'
ENV=dict(m.ENV,PATH='/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/homebrew/bin')

def require(value,message):
    if not value:raise m.CaptureError(message)

def invoke(args,timeout=30,input=None):
    r=subprocess.run(args,input=input,capture_output=True,env=ENV,timeout=timeout)
    require(r.returncode==0,'local command failed: '+args[0]+' '+r.stderr.decode(errors='replace')[:400])
    return r.stdout

def metadata(text):
    rows={};key=None
    for line in text.splitlines():
        if line.startswith('L2_SECTION '):
            key=line.split(' ',1)[1];require(key not in rows,'duplicate metadata section');rows[key]=[]
        else:
            require(key is not None,'unframed metadata');rows[key].append(line)
    expected={'settings','schemas','objects','routines','triggers','events','ledger','source','raw','identity','mapping','gold','reference'}
    require(set(rows)==expected,'incomplete metadata catalogue')
    require(all(len(x)<=1000 for x in rows.values()),'metadata catalogue limit exceeded')
    require(len(rows['settings'])==1 and len(rows['schemas'])==5,'settings/schema mismatch')
    require(not rows['events'],'persistent events present: capture coverage requires separate review')
    require(all(not x.split('\t')[3] or x.split('\t')[3] in ('InnoDB','Aria') for x in rows['objects']),'untested table engine')
    require(rows['ledger'],'empty migration ledger requires review')
    return rows

def validate_database_image(docker,reference,db_image):
    tagged=isinstance(reference,str) and reference.startswith('mariadb:')
    require(tagged or reference==db_image,'unexpected database image family/reference')
    fields='{"Id":{{json .Id}},"Os":{{json .Os}},"Architecture":{{json .Architecture}},"RepoDigests":{{json .RepoDigests}}}'
    image=json.loads(invoke(docker+['image','inspect',db_image,'--format',fields]))
    require(image.get('Id')==db_image,'resolved database image identity mismatch')
    require(image.get('Os')=='linux' and image.get('Architecture')=='arm64','unqualified database image architecture')
    if not tagged:
        digests=image.get('RepoDigests')
        require(isinstance(digests,list) and all(isinstance(x,str) for x in digests), 'missing database image provenance')
        require(any(re.fullmatch(r'(?:docker\.io/library/)?mariadb@sha256:[a-f0-9]{64}',x) for x in digests),'unverified immutable MariaDB image provenance')

class LocalSource:
    def __init__(self,context,endpoint,host,container,db_image,scope,lifetime,synthetic=False,cleanup=False):
        require(socket.gethostname().split('.')[0]==host,'local host mismatch')
        require(re.fullmatch(r'[a-f0-9]{32}',scope),'invalid capture identity')
        require(re.fullmatch(r'sha256:[a-f0-9]{64}',db_image),'immutable database image ID required')
        require(endpoint.startswith('unix:///') and not any(x in endpoint for x in ('..','\n')),'local Unix Docker endpoint required')
        if not synthetic:require(sys.platform=='linux' and endpoint=='unix:///var/run/docker.sock','Pi profile requires local Linux Docker socket')
        self.docker=['docker','--context',context];self.scope=scope;self.lifetime=lifetime;self.holder_id=None;self.synthetic=synthetic;self.registered=set()
        actual=invoke(self.docker+['context','inspect',context,'--format','{{.Endpoints.docker.Host}}']).decode().strip()
        require(actual==endpoint,'Docker endpoint mismatch')
        self.docker=['docker','--host',endpoint]
        fields='{"Id":{{json .Id}},"Image":{{json .Image}},"State":{"Health":{"Status":{{json .State.Health.Status}}}},"Config":{"Image":{{json .Config.Image}},"Labels":{{json .Config.Labels}}},"HostConfig":{"PortBindings":{{json .HostConfig.PortBindings}}},"NetworkSettings":{"Networks":{{json .NetworkSettings.Networks}}}}'
        row=json.loads(invoke(self.docker+['inspect','--format',fields,container]))
        require(row['Id']==container,'full immutable container ID required')
        require(row['Image']==db_image and row['State'].get('Health',{}).get('Status')=='healthy','database image/health mismatch')
        validate_database_image(self.docker,row['Config']['Image'],db_image)
        if synthetic:
            labels=row['Config']['Labels'];require(labels.get('org.cycling.db-assurance')=='db2','synthetic mode requires DB.2 label')
            require(not row['HostConfig']['PortBindings'] and len(row['NetworkSettings']['Networks'])==1,'DB.2 isolation mismatch')
            net=next(iter(row['NetworkSettings']['Networks']))
            require(json.loads(invoke(self.docker+['network','inspect',net]))[0]['Internal'],'DB.2 network not internal')
        self.container=container
        self.identity={'host':host,'docker_endpoint':endpoint,'container':container,'database_image':db_image,'synthetic':synthetic}
        self.epoch=self.call('epoch').strip();self.identity['database_process_epoch']=self.epoch
        self.baseline=self.sessions()
        require(cleanup or all(row[4]=='Sleep' for row in self.baseline.values()),'active pre-existing database work; owner drainage required')
        facts=self.call('preflight').splitlines()[-1].split('\t')
        require(facts[0].startswith('11.8.8-MariaDB') and facts[1]=='aarch64','unqualified server version/architecture')
    def start(self,action,*args):
        if action=='dump':
            self.call('register',args[1]);self.registered.add(args[1])
        return subprocess.Popen(self.docker+['exec','-i',self.container,'bash','-c',ADAPTER,'l2',self.scope,str(self.lifetime),action,*args],env=ENV,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT if action=='holder' else subprocess.PIPE)
    def call(self,action,*args,timeout=10):
        p=self.start(action,*args)
        try:out,err=p.communicate(SQL.encode() if action=='metadata' else None,timeout=timeout)
        except subprocess.TimeoutExpired:
            p.kill();p.communicate();raise m.CaptureError('adapter deadline: '+action)
        require(p.returncode==0,'adapter failed: '+action+' '+(err or b'').decode(errors='replace')[:400])
        return out.decode()
    def sessions(self):
        result={}
        for row in self.call('sessions').splitlines():
            fields=row.split('\t');require(len(fields)==5,'session catalogue malformed');result[fields[0]]=fields
        return result
    def resolved(self,timeout=10):
        require(self.call('epoch',timeout=timeout).strip()==self.epoch,'database process changed')
        if self.call('work-status',timeout=timeout).strip()!='0':return False
        current=self.sessions()
        # Unknown sessions are unresolved; never cancel them by username.
        return all(k==self.holder_id or (k in self.baseline and row==self.baseline[k]) for k,row in current.items())
    def cancel_owned(self,state):
        for db in [x['database'] for x in state.get('reads',[])]+([state['current']] if state.get('current') else []):
            self.call('cancel',self.scope,db)
        if state.get('holder_resource'):
            self.call('cancel-holder',state['holder_resource'],state['holder_connection'],self.epoch)

def app_material(docker,image,repo,revision,out,identity):
    require(re.fullmatch(r'[a-f0-9]{40}',revision),'full application Git revision required')
    require(invoke(['git','-C',repo,'rev-parse',revision]).decode().strip()==revision,'application revision missing')
    paths=invoke(['git','-C',repo,'ls-tree','-r','--name-only',revision]).decode().splitlines()
    selected=[x for x in paths if x.startswith('R/') or ('/' not in x and x.endswith('.R')) or x in ('renv.lock','config/platform_databases.tsv')]
    migrations=[x for x in paths if x.startswith('sql/migrations/') and x.endswith('.sql')]
    require(selected and migrations,'application code/migrations absent')
    require(all(not any(part in ('..','') for part in pathlib.PurePosixPath(x).parts) for x in selected+migrations),'unsafe application tree path')
    files={x:invoke(['git','-C',repo,'show',revision+':'+x]) for x in selected}
    check=json.loads(invoke(docker+['image','inspect','--format','{"Id":{{json .Id}},"Architecture":{{json .Architecture}},"Os":{{json .Os}}}',image]))
    require(check['Id']==image and check['Architecture']=='arm64' and check['Os']=='linux','application image identity/architecture mismatch')
    cid=invoke(docker+['create','--name','l2-image-check-'+identity,'--label','org.cycling.local-recovery='+identity,'--network','none','--entrypoint','/bin/true',image]).decode().strip()
    try:
        # Extract only tracked nonsecret application code, never image environment or home.
        with tempfile.TemporaryDirectory() as tmp:
            destinations=sorted(set('R' if x.startswith('R/') else x for x in selected))
            for root in destinations:
                target=pathlib.Path(tmp)/root;target.parent.mkdir(parents=True,exist_ok=True)
                invoke(docker+['cp',cid+':'+APPLICATION_ROOT+'/'+root,str(target)],timeout=30)
            actual={str(f.relative_to(pathlib.Path(tmp))) for f in (pathlib.Path(tmp)/'R').rglob('*') if f.is_file() or f.is_symlink()}
            require(actual=={x for x in selected if x.startswith('R/')},'unexpected or missing image R code')
            for name,data in files.items():
                f=pathlib.Path(tmp)/name
                require(f.is_file() and not f.is_symlink() and f.read_bytes()==data,'application/image mismatch: '+name)
    finally:invoke(docker+['rm',cid])
    migration_hashes={}
    material=out/'application-migrations';material.mkdir()
    for name in migrations:
        data=invoke(['git','-C',repo,'show',revision+':'+name]);base=pathlib.Path(name).name
        require(base not in migration_hashes,'duplicate migration name')
        (material/base).write_bytes(data);migration_hashes[base]=hashlib.sha256(data).hexdigest()
    return {'revision':revision,'image_id':image,'checked_code':{k:hashlib.sha256(v).hexdigest() for k,v in files.items()},'migrations':migration_hashes}

def image_export(docker,image,path):
    estimate=int(invoke(docker+['image','inspect',image,'--format','{{.Size}}']).decode().strip())
    require(shutil.disk_usage(path.parent).free>2*estimate+1024**3,'insufficient image-export headroom')
    invoke(docker+['image','save','--output',str(path),image],timeout=300)
    # Verify native export descriptors, ARM64 configuration and stored layers.
    with tarfile.open(path) as archive:
        members={x.name:x for x in archive.getmembers()}
        manifest=json.load(archive.extractfile('manifest.json'));require(len(manifest)==1,'ambiguous native image export')
        entry=manifest[0];config=archive.extractfile(entry['Config']).read();cfg=json.loads(config)
        require(cfg['architecture']=='arm64' and cfg['os']=='linux','export architecture mismatch')
        config_id='sha256:'+hashlib.sha256(config).hexdigest()
        # Classic Docker uses configuration IDs; containerd may expose OCI index IDs.
        if image!=config_id:
            name='blobs/'+image.replace(':','/');require(name in members,'export missing selected image descriptor')
            raw=archive.extractfile(name).read();require('sha256:'+hashlib.sha256(raw).hexdigest()==image,'image descriptor mismatch')
            desc=json.loads(raw)
            if 'manifests' in desc:
                choices=[x for x in desc['manifests'] if x.get('platform',{}).get('architecture')=='arm64' and x['platform']['os']=='linux']
                require(len(choices)==1,'ambiguous ARM64 image');d=choices[0]['digest'];raw=archive.extractfile('blobs/'+d.replace(':','/')).read();require('sha256:'+hashlib.sha256(raw).hexdigest()==d,'platform manifest mismatch');desc=json.loads(raw)
            require(desc['config']['digest']==config_id,'export configuration binding mismatch')
        import gzip
        layers=[]
        for name in entry['Layers']:
            f=archive.extractfile(name);head=f.read(2);f.close();f=archive.extractfile(name)
            stream=gzip.GzipFile(fileobj=f) if head==b'\x1f\x8b' else f
            h=hashlib.sha256()
            for chunk in iter(lambda:stream.read(65536),b''):h.update(chunk)
            layers.append('sha256:'+h.hexdigest());stream.close();f.close()
        require(layers==cfg['rootfs']['diff_ids'],'native export layer mismatch')
    with path.open('rb') as f:os.fsync(f.fileno())
    return {'selected_image':image,'config_id':config_id,'rootfs_diff_ids':layers,'sha256':m.file_hash(path),'bytes':path.stat().st_size}

class Acquisition(m.Capture):
    def __init__(self,source,out,preparation,app,repo,revision,prefix,acquire=5,capture=60,cancel=5,reserve=1024**3):
        super().__init__(source,out,acquire,capture,cancel)
        self.state.update(created_at_utc=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),native_lifetime_seconds=source.lifetime,format='l2-local-v1',capture_id=source.scope,preparation=preparation,prefix=prefix,source_baseline=list(source.baseline.values()))
        self.app=app;self.repo=repo;self.revision=revision;self.prefix=prefix;self.reserve=reserve
        require(re.fullmatch(r'\d{4}-\d{2}-\d{2}_\d{6}',prefix),'invalid restore prefix')
        require(source.lifetime>=acquire+capture+cancel+5,'native lifetime too short')
        self.persist()
    def run(self):
        try:
            require(shutil.disk_usage(self.output).free>self.reserve,'free-space reserve unavailable')
            # Fixed source catalogue and immutable application binding before FTWRL.
            app=app_material(self.source.docker,self.app,self.repo,self.revision,self.output,self.state['capture_id'])
            self.state['application']=app;self.state['versions_options']=self.source.call('versions')
            before=metadata(self.source.call('metadata'));self.state['metadata_plan_sha256']=hashlib.sha256(SQL.encode()).hexdigest()
            require(self.source.resolved(),'unresolved work before holder')
            self.holder=m.Holder(self.source);self.source.holder_id=self.holder.connection
            original_alive=self.holder.alive;checked=[0.]
            def alive():
                original_alive()
                if time.monotonic()-checked[0]>.5:
                    require(shutil.disk_usage(self.output).free>self.reserve,'free-space reserve crossed');checked[0]=time.monotonic()
            self.holder.alive=alive
            self.state.update(holder_connection=self.holder.connection,holder_resource=self.holder.resource,phase='ACQUIRING');self.persist()
            self.holder.query('SET SESSION lock_wait_timeout=30; FLUSH TABLES WITH READ LOCK;',self.acquire_seconds)
            self.state.update(release='HELD',phase='CAPTURING',capture_started_utc=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()));self.persist();end=time.monotonic()+self.capture_seconds
            for db in m.SCHEMAS:
                self.current=db;self.state['current']=db;self.persist()
                require(shutil.disk_usage(self.output).free>self.reserve,'free-space reserve crossed')
                def checkpoint(src,compressor,count):
                    require(shutil.disk_usage(self.output).free>self.reserve,'free-space reserve crossed')
                result=m.stream(self.source,self.holder,self.state['capture_id'],db,self.output/(db+'.sql.gz'),end,checkpoint=checkpoint)
                self.state['reads'].append(result);self.current=None;self.state['current']=None;self.persist()
            protected=metadata(self.source.call('metadata',timeout=max(.01,end-time.monotonic())))
            require(protected==before,'protected metadata changed from preparation')
            for row in protected['ledger']:
                version,name,checksum,at=row.split('\t');require(app['migrations'].get(name)==checksum,'migration/application checksum mismatch')
            require(self.source.resolved(),'owned source work unresolved at capture end')
            self.state['owned_work_receipts']=self.source.call('receipts')
            require(self.holder.query('SELECT CONNECTION_ID();',max(.01,end-time.monotonic()))==[self.holder.connection],'original holder mismatch')
            self.state.update(registration='CLOSED',resolution='RESOLVED',capture_validity='ATTESTED',phase='ATTESTED',capture_ended_utc=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()))
            m.atomic_json(self.output/'protected-metadata.json',protected)
            m.atomic_json(self.output/'source-attestation.json',{'capture_id':self.state['capture_id'],'holder_connection':self.holder.connection,'source':self.source.identity,'reads':self.state['reads'],'metadata_sha256':m.file_hash(self.output/'protected-metadata.json'),'registration':'CLOSED','owned_work_receipts':self.state['owned_work_receipts']})
            self.persist();self.attestation_durable=True
            self.release();self.state['database_released_utc']=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime());self.holder.close(self.cancel_seconds);self.state['holder_events']=self.holder.events
            self.seal();return True
        except (Exception,KeyboardInterrupt) as exc:
            if not self.attestation_durable:self.state['capture_validity']='INVALID'
            self.state['invalid_reasons'].append(str(exc));self.state['phase']='FAILED';self.state['package']='UNSEALED'
            try:self.persist()
            except OSError:pass
            self.resolve_failure()
            if self.holder and self.state['resolution']=='RESOLVED':
                try:self.holder.close(self.cancel_seconds,cancel=self.state['release']=='NOT_ACQUIRED')
                except Exception as closing:self.state.update(resolution='UNRESOLVED',release='UNKNOWN');self.state['invalid_reasons'].append(str(closing))
            try:self.persist()
            except OSError:pass
            return False
    def resolve_failure(self):
        if self.current not in self.source.registered:self.current=None
        super().resolve_failure()

    def seal(self):
        require(self.state['release']=='RELEASED' and self.state['resolution']=='RESOLVED','cannot seal unresolved release')
        super().seal() # M1 gzip/byte verification; replace its dump-only names below.
        self.state['package']='UNSEALED'
        manifest=json.loads((self.output/'manifest.json').read_text())
        for entry in manifest['files']:
            old=self.output/entry['file'];new=self.output/(self.prefix+'_'+entry['file']);old.rename(new);entry['file']=new.name
        m.atomic_json(self.output/'manifest.json',manifest)
        (self.output/'SHA256SUMS').write_text(''.join(x['sha256']+'  '+x['file']+'\n' for x in manifest['files']))
        exports={}
        for name,image in [('platform',self.app),('mariadb',self.source.identity['database_image'])]:exports[name]=image_export(self.source.docker,image,self.output/(name+'-image.tar'))
        self.state.update(package='SEALED',phase='COMPLETE');self.persist()
        m.atomic_json(self.output/'acquisition.json',{'format':'l2-external-acquisition-v1','tool_sha256':{name:m.file_hash(P/name) for name in ['local_recovery_capture.py','local_recovery_source.sh','local_recovery_metadata.sql','maintenance_capture.py']},'capture_id':self.state['capture_id'],'source':self.source.identity,'application':self.state['application'],'preparation':self.state['preparation'],'images':exports,'admin_attempt':'NOT_CREATED_EXTERNAL_RECORD','routine_freshness':'NOT_ADVANCED','retention':'NOT_RUN','maintenance':'OWNER_CONTROLLED_NOT_AUTOMATED','maintenance_exit':'NOT_AUTHORISED_BY_CAPTURE','source_attestation_sha256':m.file_hash(self.output/'source-attestation.json')})
        files=sorted(f for f in self.output.rglob('*') if f.is_file())
        m.atomic_json(self.output/'package.json',{'capture_id':self.state['capture_id'],'files':[{'file':str(f.relative_to(self.output)),'sha256':m.file_hash(f),'bytes':f.stat().st_size} for f in files]})
        (self.output/'PACKAGE-SHA256SUMS').write_text(''.join(m.file_hash(f)+'  '+str(f.relative_to(self.output))+'\n' for f in files+[self.output/'package.json']))
        for f in self.output.rglob('*'):
            if f.is_file():
                f.chmod(0o600)
                with f.open('rb') as stream:os.fsync(stream.fileno())
        fd=os.open(self.output,os.O_RDONLY);os.fsync(fd);os.close(fd)

def verify(out,execution=True):
    out=pathlib.Path(out);require(out.is_dir() and not out.is_symlink(),'unsafe package directory')
    require(all(not f.is_symlink() for f in out.rglob('*')),'symlink package member')
    state=json.loads((out/'state.json').read_text());package=json.loads((out/'package.json').read_text())
    require(state['phase']=='COMPLETE' and state['capture_validity']=='ATTESTED' and state['package']=='SEALED' and state['resolution']=='RESOLVED' and state['release']=='RELEASED','acquisition incomplete/invalid')
    expected=set()
    for row in package['files']:
        require(row['file'] not in expected,'duplicate package member')
        f=out/row['file'];require(not f.is_symlink() and f.resolve().is_relative_to(out.resolve()) and f.is_file(),'unsafe package member')
        require(f.stat().st_size==row['bytes'] and m.file_hash(f)==row['sha256'],'package member checksum mismatch: '+row['file']);expected.add(row['file'])
    checksum_names=[]
    for line in (out/'PACKAGE-SHA256SUMS').read_text().splitlines():
        h,name=line.split('  ',1);checksum_names.append(name);require(name in expected or name=='package.json','unexpected checksum member');require(m.file_hash(out/name)==h,'package checksum mismatch')
    require(len(checksum_names)==len(set(checksum_names)) and set(checksum_names)==expected|{'package.json'},'incomplete package checksum inventory')
    allowed=expected|{'package.json','PACKAGE-SHA256SUMS'}|({'execution.json'} if execution else set())
    require({str(f.relative_to(out)) for f in out.rglob('*') if f.is_file()}==allowed,'package membership mismatch')
    if execution:
        require(not (out/'execution.json').is_symlink(),'unsafe execution receipt')
        receipt=json.loads((out/'execution.json').read_text());require(receipt['worker_exit']==0 and receipt['capture_id']==state['capture_id'] and receipt['package_sha256']==m.file_hash(out/'package.json') and receipt['state_sha256']==m.file_hash(out/'state.json'),'execution receipt mismatch')
    return state

def parser():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('mode',choices=['capture','verify','cleanup']);p.add_argument('output')
    p.add_argument('--context');p.add_argument('--endpoint');p.add_argument('--host');p.add_argument('--container');p.add_argument('--database-image');p.add_argument('--platform-image');p.add_argument('--platform-repo');p.add_argument('--revision');p.add_argument('--prefix');p.add_argument('--preparation');p.add_argument('--synthetic',action='store_true')
    p.add_argument('--acquire-seconds',type=int,default=10);p.add_argument('--capture-seconds',type=int,default=300);p.add_argument('--cancel-seconds',type=int,default=10);p.add_argument('--reserve-bytes',type=int,default=1024**3);p.add_argument('--worker',action='store_true',help=argparse.SUPPRESS)
    return p

def main():
    os.umask(0o077);args=parser().parse_args();out=pathlib.Path(args.output).absolute()
    if args.mode=='verify':verify(out);print('L2_PACKAGE_VERIFIED');return 0
    if args.mode=='capture' and not args.worker:
        require(not out.exists() and not out.is_symlink(),'output already exists; no resume')
        deadline=args.acquire_seconds+args.capture_seconds+args.cancel_seconds+900
        try:r=subprocess.run([sys.executable,str(pathlib.Path(__file__).resolve())]+sys.argv[1:]+['--worker'],env=ENV,timeout=deadline)
        except (subprocess.TimeoutExpired,KeyboardInterrupt):return 1
        if r.returncode:
            if (out/'state.json').is_file():
                state=json.loads((out/'state.json').read_text())
                if state['capture_validity']!='ATTESTED':state['capture_validity']='INVALID'
                state['package']='UNSEALED';state['phase']='FAILED';state['invalid_reasons'].append('worker exit '+str(r.returncode));m.atomic_json(out/'state.json',state)
                m.atomic_json(out/'execution-failure.json',{'worker_exit':r.returncode,'capture_id':state['capture_id'],'acquisition':'REJECTED'})
            return r.returncode
        state=verify(out,execution=False)
        m.atomic_json(out/'execution.json',{'capture_id':state['capture_id'],'worker_exit':0,'package_sha256':m.file_hash(out/'package.json'),'state_sha256':m.file_hash(out/'state.json')})
        verify(out);print('L2_ACQUISITION_COMPLETE');return 0
    require(args.context and args.endpoint and args.host and args.container and args.database_image,'explicit local identity arguments required')
    if args.mode=='cleanup':
        state=json.loads((out/'state.json').read_text());require(not (out/'execution.json').exists(),'accepted package cannot be cleaned by failure command')
        source=LocalSource(args.context,args.endpoint,args.host,args.container,args.database_image,state['capture_id'],10,args.synthetic,cleanup=True)
        require(source.identity==state['source'],'cleanup source identity mismatch')
        source.baseline={row[0]:row for row in state['source_baseline']}
        if not source.resolved():source.cancel_owned(state)
        end=time.monotonic()+15
        while not source.resolved() and time.monotonic()<end:time.sleep(.1)
        require(source.resolved(),'owned/unknown work remains unresolved; maintain maintenance')
        state['cleanup_owned_receipts']=source.call('receipts')
        state.update(capture_validity='INVALID',resolution='RESOLVED',release='RELEASED_BY_SESSION_TERMINATION',phase='OWNER_CLEANED');m.atomic_json(out/'state.json',state);print('L2_OWNER_CLEANUP_VERIFIED');return 0
    for name in ('platform_image','platform_repo','revision','prefix','preparation'):require(getattr(args,name),'missing '+name)
    prep=json.loads(pathlib.Path(args.preparation).read_text());require(set(prep)=={'owner','authority','maintenance_entered_utc','schedules_suspended','drainage_verified','custody_acknowledged','nonsecret_configuration'},'preparation fields mismatch')
    require(all(prep[k] is True for k in ('schedules_suspended','drainage_verified','custody_acknowledged')),'owner preparation incomplete')
    require(isinstance(prep['nonsecret_configuration'],dict) and set(prep['nonsecret_configuration'])<= {'configuration_revision','runtime_architecture','runtime_versions'},'nonsecret configuration allowlist mismatch')
    require(args.acquire_seconds>0 and args.capture_seconds>0 and args.cancel_seconds>0 and args.reserve_bytes>0,'invalid bounds')
    scope=uuid.uuid4().hex;source=LocalSource(args.context,args.endpoint,args.host,args.container,args.database_image,scope,args.acquire_seconds+args.capture_seconds+args.cancel_seconds+5,args.synthetic)
    c=Acquisition(source,out,prep,args.platform_image,args.platform_repo,args.revision,args.prefix,args.acquire_seconds,args.capture_seconds,args.cancel_seconds,args.reserve_bytes)
    import signal
    def interrupted(*_):raise m.CaptureError('controller interrupted')
    signal.signal(signal.SIGTERM,interrupted);signal.signal(signal.SIGHUP,interrupted)
    return 0 if c.run() else 1
if __name__=='__main__':
    try:sys.exit(main())
    except Exception as exc:print('L2_REFUSED: '+str(exc),file=sys.stderr);sys.exit(1)
