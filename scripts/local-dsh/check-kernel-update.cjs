// Node 24. Pass the public releases JSON and PTK to replay a download with simulated NetworkKit.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const {stripTypeScriptTypes} = require('node:module');
const path = require('node:path');
const code = fs.readFileSync(path.join(__dirname,'../../entry/src/main/ets/kuikly/native/DshKernelUpdate.ets'),'utf8')
  .replace(/^import .*$/gm,'').replace(/^export /gm,'');
const releases = JSON.parse(fs.readFileSync(process.argv[2]));
const file = fs.readFileSync(process.argv[3]);
const version = file.subarray(0,512).toString().split('|')[2];
let requestCount=0, installs=0, cleared=0, received=0, truncate=false, enabled=false, last=0;
const prefs = {getPreferences:()=>({
  get: k=>k==='automatic'?enabled:last, put(k,v){if(k==='automatic') enabled=v; else last=v;},flush(){}
})};
const host = {running:{version:'0.3.0-rc.2'},install(root,temp,v){
  assert.equal(v,version); assert.equal(received,file.length); installs++;
}};
const disk = {OpenMode:{},open(){received=0;return {fd:1}},close(){},unlinkSync(){cleared++},
  writeSync(fd,data){received+=data.byteLength;return data.byteLength}};
const http = {HttpDataType:{},createHttp(){
  const callbacks={};
  return {on(k,f){callbacks[k]=f},off(k){delete callbacks[k]},destroy(){},
    request(url){requestCount++;
      if(requestCount<=2){
        assert.equal(url,'https://raw.githubusercontent.com/ChunYu520/PureTalk-Kernel/main/releases.json');
        if(requestCount===2)return {responseCode:503};
      } else assert.equal(url,'https://api.github.com/repos/ChunYu520/PureTalk-Kernel/releases?per_page=30');
      return {responseCode:200,result:JSON.stringify(releases)}},
    async requestInStream(url){
      assert.equal(url,'https://github.com/ChunYu520/PureTalk-Kernel/releases/download/dsh-v'+version+'/PureTalk-'+version+'.ptk');
      const bytes=truncate?file.subarray(0,2048):file;
      for(let i=0;i<bytes.length;i+=65536)callbacks.dataReceive(bytes.subarray(i,i+65536));
      callbacks.dataEnd();return 200;
    }};
}};
const {latest,rank,update} = Function('http','fs','preferences','DshKernelImport',
  stripTypeScriptTypes(code)+'\nreturn {latest,rank,update:DshKernelUpdate}')(http,disk,prefs,host);
async function test(){
  assert(rank('0.3.0-rc.10')>rank('0.3.0-rc.9'));
  assert(rank('0.3.0')>rank('0.3.0-rc.10'));
  assert.equal(rank('0.4.0'),-1);
  assert.equal(await update.daily({}),undefined);
  assert.equal(requestCount,0);
  await update.setAutomatic({},true);
  const candidate=await update.daily({});
  assert.equal(candidate.version,version);
  assert.equal(candidate.size,file.length);
  assert.equal(await update.daily({}),undefined);
  assert.equal(requestCount,1);
  assert.deepEqual(await update.check(),candidate);
  assert.equal(requestCount,3);
  assert.equal(latest(releases,version),undefined);
  assert.equal(latest(releases,'0.3.0'),undefined);
  const invalid=structuredClone(releases);
  for(const r of invalid)for(const a of r.assets)a.browser_download_url='https://example.invalid';
  assert.equal(latest(invalid,host.running.version),undefined);
  const ctx={filesDir:'/files',cacheDir:'/cache'};
  truncate=true;
  await assert.rejects(update.download(ctx,candidate,()=>{}),/不完整/);
  assert.equal(installs,0);
  truncate=false;
  await update.download(ctx,candidate,()=>{});
  assert.equal(installs,1);
  assert.equal(cleared,2);
  assert.equal(host.busy,false);
  console.log('Release selection, opt-in, throttle, URL validation, truncated and complete stream passed',candidate);
}
test().catch(e=>{console.error(e);process.exitCode=1});
