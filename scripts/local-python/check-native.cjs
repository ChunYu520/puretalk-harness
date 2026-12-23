// Simulate the file picker and ArkUI bridge only. Replay real WASI output from check-browser.cjs.
const assert=require('node:assert/strict');
const {stripTypeScriptTypes}=require('node:module');
const disk=require('node:fs'), crypto=require('node:crypto'),path=require('node:path');
const read=name=>disk.readFileSync('entry/src/main/ets/hds/'+name+'.ets','utf8');
const strip=s=>stripTypeScriptTypes(s.replace(/^import .*$/gm,'').replaceAll('export ',''));
const blocks=Function(strip(read('StaticPage').split('@Component')[0])+'\nreturn staticBlocks')();
const sample='<style>h1{color:#123456;font-size:22px}</style><h1>Hello</h1><script>fetch("x")</script>'+
 '<iframe src="https://example.invalid">frame</iframe><meta http-equiv="refresh"><p style="background:#eee">world</p>';
const rows=blocks(sample);
assert.deepEqual(rows.map(r=>r.text),['Hello','world']);
assert.equal(rows[0].size,22);assert.equal(rows[0].color,'#123456');assert.equal(rows[1].background,'#eee');
assert.equal(blocks('<p style="color:url(https://example.invalid)">sample</p>')[0].color,'');
assert(blocks('<p>1</p>'.repeat(300)).length<=160);
const structured=blocks('<table><tr><th>Name</th><th>Score</th></tr><tr><td>A</td><td>70</td></tr></table><pre><code>  a &lt; b\n  c</code></pre>');
assert.deepEqual(structured[0].table.map(r=>r.cells),[['Name','Score'],['A','70']]);
assert.equal(structured[0].table[0].bold,true);
assert.equal(structured[1].code,true);
assert.equal(structured[1].text,'  a < b\n  c');
assert.equal(blocks('<script>location="url"</script><iframe src="bad"></iframe>').length,0);
assert(!/\b(Web|RichText|Image|Link)\s*\(/.test(read('StaticPage')));
const root=disk.mkdtempSync(path.resolve('.hvigor/native104-'));
const csv=path.resolve('scripts/local-python/scores.csv');
const fs={OpenMode:{},open:(p,mode)=>({fd:disk.openSync(p,p===csv?'r':'w')}),stat:disk.fstatSync,
 read:(fd,buf)=>disk.readSync(fd,Buffer.from(buf)),write:(fd,buf)=>disk.writeSync(fd,Buffer.from(buf)),
 close:f=>disk.closeSync(f.fd),mkdirSync:p=>disk.mkdirSync(p),renameSync:disk.renameSync,readText:p=>disk.readFileSync(p,'utf8')};
const mock={fs,parseObject:JSON.parse,cryptoFramework:{createMd:()=>{const h=crypto.createHash('sha256');return {
 update:({data})=>h.update(data),digest:()=>({data:h.digest()})};}},
 DshOhosContext:{require:()=>({filesDir:root})},picker:{DocumentViewPicker:class {select(){return [csv]}}},
 util:{generateRandomUUID:()=>crypto.randomUUID()},pathExists:disk.existsSync,bytesToHex:b=>b.toString('hex'),
 utf8Encode:s=>new TextEncoder().encode(s),utf8Decode:b=>new TextDecoder().decode(b),
 encodeBase64Std:b=>Buffer.from(b).toString('base64'),decodeBase64Std:s=>Buffer.from(s,'base64'),
 promptAction:{showToast(){}},jsonString:(o,k)=>o[k]||'',mapOf:(k,v)=>Object.fromEntries(k.map((s,i)=>[s,v[i]])),
 saveConversationFile:(name,data)=>{disk.writeFileSync(path.join(root,name),data);return true;}};
const mockWeb = {WebviewController:class{}};
const service=read('PureTalkPython').replace('@Component','').replace('export struct','class').split('  build() {')[0]+'}\n';
const compiled=strip(service+read('PureTalkCode')+'\n'+read('PythonRepair').split('@Component')[0]);
const load=()=>Function(...Object.keys(mock),'webview',compiled+'\nreturn PureTalkCode')(...Object.values(mock),mockWeb);
const {PureTalkPython,lineDiff,validateFiles}=Function(...Object.keys(mock),'webview',compiled+
 '\nreturn {PureTalkPython,lineDiff,validateFiles}')(...Object.values(mock),mockWeb);
async function actual(code){
  const raw=await require('./check.cjs')(code);
  raw.files=raw.artifacts.map(f=>({name:f.name,size:f.bytes.length,data:Buffer.from(f.bytes).toString('base64')}));
  const controller=new PureTalkPython();
  controller.web.runJavaScript=async()=>Buffer.from(JSON.stringify(raw)).toString('base64');
  return new Promise(resolve=>{controller.job.complete=resolve;controller.poll();});
}
async function test(){
  const original=disk.readFileSync('.hvigor/104-code.py','utf8');
  const args={session:'test',id:'turn:1',language:'python',source:original,original};
  let host=load(),runs=0;
  const call=(action,extra={})=>host.handle({...args,action,...extra});
  assert.equal((await call('inspect')).status,'待运行');
  const picked=await call('pick');
  const summary=disk.readFileSync('.hvigor/104-summary.csv');
  host.execute=job=>{
    runs++;assert.deepEqual(Buffer.from(job.csv,'base64'),disk.readFileSync(csv));
    assert.equal(Buffer.from(job.code,'base64').toString(),original);
    const reply=JSON.parse(disk.readFileSync('.hvigor/run-70.json'));
    job.complete({status:'成功',log:reply.log.split('\n')[0],files:reply.files,visual:reply.log.split('PT1 ')[1]});
  };
  await call('run',{inputId:'stale'});assert.equal(runs,0);
  assert.match((await call('run',{inputId:picked.inputId})).files,/summary.csv:26\|groups.csv:/);
  host=load();
  const restored=await call('inspect');
  assert.equal(restored.status,'成功');assert.equal(restored.input,'');
  const replaced=await call('pick');
  assert.match(replaced.status,/上次结果/);
  await call('clear');
  assert.equal((await call('inspect',{session:'other'})).files,'');
  assert.equal((await call('inspect',{id:'turn:2'})).files,'');
  await call('export',{name:'summary.csv',run:'old'});
  await call('export',{name:'../summary.csv',run:restored.run});
  await call('export',{name:'unknown.csv',run:restored.run});
  assert.equal(disk.existsSync(path.join(root,'summary.csv')),false);
  assert.match((await call('view',{name:'groups.csv',run:restored.run})).preview,/80-100,2/);
  await call('export',{name:'summary.csv',run:restored.run});
  await call('export',{name:'groups.csv',run:restored.run});
  assert.match(disk.readFileSync(path.join(root,'groups.csv'),'utf8'),/60-79,1/);
  assert.deepEqual(disk.readFileSync(path.join(root,'summary.csv')),summary);
  host.show=(action,source,done)=>done('print(42)');
  const edited=await call('edit');
  assert.equal(edited.source,'print(42)');assert.equal(edited.files,'');
  assert.equal(runs,1);
  await call('save',{language:'html',source:sample,original:sample});
  assert.equal(disk.readFileSync(path.join(root,'page.html'),'utf8'),sample);
  for(const name of ['../x.csv','foo.js','input.csv','/tmp/log.txt'])assert.throws(()=>validateFiles([{name,data:'',size:0}]));
  const malformed=await actual('print("before");print("PT1 {bad");print("after");open("safe.txt","w").write("ok")');
  assert.equal(malformed.visual,'{bad');assert.equal(malformed.log,'before\nafter');assert.equal(malformed.files[0].name,'safe.txt');
  const multi=await actual('open("note.txt","w").write("hello");open("result.json","w").write("{}")');
  assert.deepEqual(multi.files.map(f=>[f.name,f.size]),[['note.txt',5],['result.json',2]]);
  const partial=await actual('print("still here");open("bad.json","w").write("{");open("valid.txt","w").write("ok")');
  assert.deepEqual(partial.files.map(f=>f.name),['valid.txt']);
  assert.match(partial.log,/still here.*\n部分产物/);
  assert.equal((await actual('print("x"*17000)')).status,'资源超限');
  assert.equal((await actual('x=bytearray(90000000)')).status,'资源超限');
  const late=new PureTalkPython();
  const replies=[];
  late.job.complete=v=>replies.push(v.status);
  late.job.cancelled=true;
  late.finish({status:'成功',files:[]});
  late.finish({status:'成功',files:[]});
  assert.deepEqual(replies,['已取消']);
  const timeout=new PureTalkPython();
  timeout.job.complete=v=>replies.push(v.status);
  timeout.web.runJavaScript=async()=>Buffer.from('{"status":"timeout"}').toString('base64');
  await timeout.poll();
  assert.deepEqual(replies,['已取消','已超时']);
  const legacy=path.join(root,'local-results',disk.readdirSync(path.join(root,'local-results'))[0]);
  disk.writeFileSync(legacy,JSON.stringify({source:original,status:'成功',log:'legacy',artifact:summary.toString('base64')}));
  assert.equal((await call('inspect')).files,'summary.csv:26');
  disk.writeFileSync(legacy,'{');
  const recovered=await call('inspect');
  assert.equal(recovered.source,original);assert.equal(recovered.files,'');assert.equal(recovered.status,'历史结果不可用');
  await repairFlow();
  console.log('Static HTML, input binding, persistence, export, editing, session isolation passed (simulated ArkUI).');
}
async function repairFlow(){
  const url=require('node:url').pathToFileURL(path.resolve('.hvigor/local-dsh-0.3.0-rc.3/node_modules/ohdsh-api-facade/lib/puretalk.js'));
  const {repairRequest}=await import(url);
  const model={provider:'example',model:'test'};
  const settings={namespaces:[{ns:'llm-pi-ai',value:{providers:{example:{baseURL:'https://example.invalid/v1',apiKeyEnv:'TEST_KEY'}}}}]};
  const host=load(), original='print(6*7',code='print(6*7)';
  const args={session:'repair',id:'test',language:'python',source:original,original};
  const call=(action,extra={})=>host.handle({...args,action,...extra});
  const picked=await call('pick');
  let count=0,requests=0,mode='cancel',failure;
  host.show=()=>{};
  host.execute=job=>{
    count++;
    actual(Buffer.from(job.code,'base64').toString()).then(r=>job.complete(r));
  };
  const failed=await call('run',{inputId:picked.inputId});
  assert.equal(failed.status,'语法错误');
  host.repair=(session,source,issue,done)=>{
    (async()=>{
      assert.equal(issue,'SyntaxError @ 1');
      const repair={sessionId:session,source,issue,history:'PRIVATE_HISTORY',csv:'PRIVATE_FILE'};
      const send=async(url,opts)=>{
        requests++;
        assert.equal(url,'https://example.invalid/v1/chat/completions');
        const payload=JSON.parse(opts.body);
        assert.deepEqual(payload,{model:'test',messages:[{role:'user',content:preview.prompt}],stream:false,max_tokens:4096});
        assert.doesNotMatch(opts.body,/PRIVATE_|A,40|scores.csv|Traceback|inputId|name,score/);
        return Response.json({choices:[{message:{content:'```python\n'+code+'\n```'}}]});
      };
      const request=a=>repairRequest(a,model,settings,async()=>({value:'synthetic'}),send);
      const preview=await request(repair);
      assert.equal(preview.status,'preview');
      if(mode==='cancel')return done('');
      const result=await request({...repair,approval:preview.revision});
      assert.equal(result.source,code);
      assert.match(lineDiff(source,result.source),/− print\(6\*7\n\+ print\(6\*7\)/);
      done(mode==='keep'?'':result.source);
    })().catch(e=>{failure=e;done('');});
  };
  assert.equal((await call('fix',{run:failed.run})).source,original);
  assert.equal(requests,0);
  mode='keep';assert.equal((await call('fix',{run:failed.run})).source,original);
  mode='apply';const applied=await call('fix',{run:failed.run});
  if(failure)throw failure;
  assert.equal(applied.source,code);assert.equal(requests,2);assert.equal(count,1);
  const success=await call('run',{inputId:picked.inputId,source:code});
  assert.match(success.log,/42$/);assert.equal(success.status,'成功');assert.equal(count,2);
  assert.match(success.history,/v1 · 语法错误.*AI 修正.*v2 · 成功/);
  console.log('Verified repair preview, cancel, keep, apply, payload isolation and explicit rerun:',success.history);
}
test().catch(e=>{console.error(e);process.exitCode=1});
