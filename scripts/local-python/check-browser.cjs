// Exercise the actual local page with CSP in a fresh Chromium profile.
const {spawn}=require('node:child_process'), fs=require('node:fs'), path=require('node:path'), assert=require('node:assert/strict');
const root=fs.mkdtempSync(path.resolve('.hvigor/edge104-'));
const browser=spawn(process.argv[2],['--headless=new','--no-first-run','--disable-background-networking','--remote-debugging-port=0','--user-data-dir='+root,'about:blank'],{windowsHide:true,stdio:'ignore'});
const pause=ms=>new Promise(r=>setTimeout(r,ms));
const url=require('node:url').pathToFileURL(path.resolve('entry/src/main/resources/rawfile/python/host.html')).href;
async function test(){
  const f=path.join(root,'DevToolsActivePort');
  for(let i=0;i<100&&!fs.existsSync(f);i++)await pause(100);
  const port=parseInt(fs.readFileSync(f,'utf8'));
  const pages=await (await fetch('http://127.0.0.1:'+port+'/json/list')).json();
  const ws=new WebSocket(pages.find(p=>p.type==='page').webSocketDebuggerUrl);
  await new Promise(r=>ws.onopen=r);
  let id=0;
  const pending=new Map();
  ws.onmessage=e=>{const m=JSON.parse(e.data);pending.get(m.id)?.(m.result);};
  const send=(method,params={})=>new Promise(r=>{pending.set(++id,r);ws.send(JSON.stringify({method,id,params}));});
  const js=async expression=>{const v=await send('Runtime.evaluate',{expression,returnByValue:true});if(v.exceptionDetails)throw Error(v.result.description);return v.result.value;};
  try {
    await send('Page.navigate',{url});
    for(let i=0;i<100&&!(await js("typeof startPython==='function'"));i++)await pause(100);
    async function run(s,stop=false,csv='MSwy'){
      const start=Date.now();
      assert(await js("startPython('"+Buffer.from(s).toString('base64')+"','"+csv+"')"));
      if(stop){await pause(1200);await js('stopPython()');}
      for(let i=0;i<170;i++){
        await pause(100);
        const data=await js('pollPython()');
        if(data){
          assert.notEqual(data,'blocked');
          const r=JSON.parse(Buffer.from(data,'base64').toString());
          console.log(r.status,Date.now()-start,r.ms,r.reason,r.log.slice(-80));
          return r;
        }
      }
      throw Error('no reply');
    }
    const r=await run(fs.readFileSync('.hvigor/104-code.py','utf8'),false,
      fs.readFileSync('scripts/local-python/scores.csv').toString('base64'));
    assert.equal(r.status,'ok');
    function verify(out,mean,rate,counts){
      assert.equal(out.status,'ok');
      const [summary,pt]=out.log.trim().split('\n');
      assert.equal(summary,'平均值 '+mean+' 及格率 '+rate+'%');
      const rows=JSON.parse(pt.slice(4)).rows;
      assert.deepEqual(rows.map(a=>a[1]),counts);
      assert.deepEqual(out.files.map(f=>f.name),['summary.csv','groups.csv']);
      const [a,b]=out.files.map(f=>Buffer.from(f.data,'base64').toString());
      assert.equal(a,'mean,pass_percent\r\n'+mean+','+rate+'\r\n');
      assert.equal(b,'group,count\r\n'+rows.map(row=>row.join(',')+'\r\n').join(''));
      fs.writeFileSync('.hvigor/run-'+mean+'.json',JSON.stringify(out));
    }
    verify(r,70,75,[1,1,2]);
    const alt=await run(fs.readFileSync('.hvigor/104-code.py','utf8'),false,
      fs.readFileSync('scripts/local-python/second.csv').toString('base64'));
    verify(alt,55,50,[2,2,0]);
    fs.writeFileSync('.hvigor/104-summary.csv',Buffer.from(r.files[0].data,'base64'));
    assert.equal(fs.readFileSync('.hvigor/104-summary.csv','utf8'),'mean,pass_percent\r\n70,75\r\n');
    assert.match((await run('x=')).log,/SyntaxError/);
    const streaming=Buffer.from("print('live marker')\nwhile True: pass").toString('base64');
    assert(await js("startPython('"+streaming+"','')"));
    let progress='';
    for(let i=0;i<50&&!progress;i++){await pause(100);progress=await js('pollPythonLive()');}
    assert.equal(progress[0],'~');
    assert.match(Buffer.from(progress.slice(1),'base64').toString(),/live marker/);
    assert.equal(await js('pollPython()'),'');
    await js('stopPython()');await pause(150);
    const stopped=JSON.parse(Buffer.from(await js('pollPythonLive()'),'base64').toString());
    assert.equal(stopped.status,'cancelled');
    assert.match(stopped.log,/live marker/);
    console.log('Live WASI output observed before completion; cancelled output retained');
    assert.equal((await run('print(7)')).log,'7\n');
    assert.equal((await run('while True: pass')).status,'timeout');
    assert.equal((await run('print(6*7)')).log,'42\n');
  }finally{ws.send(JSON.stringify({id:++id,method:'Browser.close'}));ws.close();}
}
test().catch(e=>{console.error(e);browser.kill();process.exitCode=1});
