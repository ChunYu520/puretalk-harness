'use strict';
// Trusted, bundled page only. No HTML preview or native object is injected here.
const unpack = s => {
  const raw=atob(s), b=new Uint8Array(raw.length);
  for(let i=0;i<b.length;i++) b[i]=raw.charCodeAt(i);
  return b;
};
const pack = b => {
  let text='';
  for(let i=0;i<b.length;i+=8192)text+=String.fromCharCode(...b.subarray(i,i+8192));
  return btoa(text);
};
const wasm=unpack(wasm64), zip=unpack(zip64);
const blob=URL.createObjectURL(new Blob(['('+pythonWorker.toString()+')()'],{type:'text/javascript'}));
let terminate, result='', running=false, cancelled=false, progress='', lastSent='';
function invoke(source,csv,limit,live=false) {
  return new Promise(resolve=>{
    const w=new Worker(blob);
    let timer;
    const finish=r=>{
      if(terminate!==stop)return;
      w.terminate();clearTimeout(timer);terminate=null;
      if(live && !r.log)r.log=progress;
      resolve(r);
    };
    const stop=()=>finish({status:'cancelled'});
    terminate=stop;
    w.onerror=()=>finish({status:'error',reason:'运行环境不可用'});
    w.onmessage=e=>{
      if(terminate!==stop)return;
      if(typeof e.data.progress==='string'){
        if(live)progress=e.data.progress;
      }else if(!e.data.started)finish(e.data);
    };
    timer=setTimeout(()=>finish({status:'timeout'}),limit);
    w.postMessage({source,wasm,zip,csv,live});
  });
}
function stopPython(){cancelled=true;terminate?.();}
function pollPython(){return result;}
function pollPythonLive(){
  if(result || progress===lastSent)return result;
  lastSent=progress;
  return '~'+pack(new TextEncoder().encode(progress));
}
async function launch(source,csv) {
  const probe=await invoke(String.raw`import csv, os
assert not os.environ.get('API_KEY')
assert list(csv.reader(open('input.csv')))==[['1','2']]
for name,mode in [('input.csv','w'),('../x','w'),('/etc/passwd','r')]:
    try: open(name,mode)
    except OSError: pass
    else: raise RuntimeError()
try:
    import socket
    socket.socket()
except (ImportError,OSError): pass
else: raise RuntimeError()
open('summary.csv','w').write("ok")
print("pass")`,new Uint8Array([49,44,50]),6000);
  if(cancelled)return {status:'cancelled'};
  if(probe.status!=='ok'||probe.log!=='pass\n'||pack(probe.artifact)!=='b2s=')throw Error();
  return await invoke(source,csv,8000,true);
}
function startPython(code64,csv64) {
  if(running)return false;
  running=true;result='';cancelled=false;progress='';lastSent='';
  const source=new TextDecoder('utf-8',{fatal:true}).decode(unpack(code64));
  if(!source || code64.length>45000 || csv64.length>700000)throw Error();
  launch(source,csv64?unpack(csv64):null).then(r=>{
    result=pack(new TextEncoder().encode(JSON.stringify({
      status:r.status,log:r.log||'',reason:r.reason||'',ms:r.ms||0,
      files:(r.artifacts||[]).map(f=>({name:f.name,size:f.bytes.length,data:pack(f.bytes)}))
    })));
  }).catch(()=>{result='blocked';}).finally(()=>{running=false;});
  return true;
}
