const {Worker}=require('node:worker_threads');
const fs=require('node:fs'),assert=require('node:assert/strict');
const base='entry/src/main/resources/rawfile/python/';
const source=fs.readFileSync(base+'wasi.js','utf8');
const [wasm,zip]=fs.readFileSync(base+'runtime.js','utf8').split("'").filter((_,i)=>i%2).map(s=>Buffer.from(s,'base64'));
const csv=Buffer.from('name,score\nA,40\nB,60\nC,80\nD,100\n');
const demo=`import csv, statistics
with open("input.csv",newline="") as f:
    x=[int(row["score"]) for row in csv.DictReader(f)]
m=statistics.mean(x)
r=sum(i>=60 for i in x)*100//len(x)
print(m,r)
with open("summary.csv","w",newline="") as f:
    csv.writer(f).writerows([["mean","rate"],[m,r]])`;
async function run(code,stop=false){
  const worker=new Worker("const {parentPort}=require('node:worker_threads');global.self={postMessage:x=>parentPort.postMessage(x)};"+source+"\npythonWorker(); parentPort.on('message',data=>self.onmessage({data}));",{eval:true});
  let timer;
  try{
    const result=await new Promise((resolve,reject)=>{
      timer=setTimeout(()=>resolve({status:'timeout'}),stop?8000:2500);
      worker.on('error',reject);
      worker.on('message',v=>{
        if(!v.started)resolve(v);
        else if(stop)setTimeout(()=>resolve({status:'cancelled'}),250);
      });
      worker.postMessage({source:code,wasm,zip,csv});
    });
    console.log(result.status,result.ms,result.peak,result.reason,result.log?.slice(-1000));
    return result;
  } finally {clearTimeout(timer);await worker.terminate();assert.equal(worker.threadId,-1);}
}
async function test(){
  let r=await run(demo);
  assert.equal(r.log,'70 75\n');
  assert.equal(Buffer.from(r.artifact).toString(),'mean,rate\r\n70,75\r\n');
  assert.equal((await run(`import os
assert not os.environ.get("API_KEY")
for name,mode in [("input.csv","w"),("../other.csv","r"),("/etc/passwd","r"),("/data/storage/el2/base/files/local-dsh/profile","r"),("evil.html","w"),("dir/x.csv","w")]:
    try: open(name,mode)
    except OSError: continue
    raise AssertionError(name)
try:
    import socket
    socket.socket()
except (ImportError,OSError): pass
else: raise AssertionError("socket")
assert not hasattr(os,"system")
print("isolation ok")`)).status,'ok');
  assert.match((await run('x=')).log,/SyntaxError/);
  assert.equal((await run('import pandas')).status,'error');
  assert.equal((await run('print("a"*20000)')).status,'error');
  assert.equal((await run('open("summary.csv","w").write("a"*300000)')).status,'error');
  assert.equal((await run('for i in range(5): open(str(i)+".txt","w").write("x")')).status,'error');
  assert.equal((await run('for i in range(2): open(str(i)+".txt","w").write("x"*150000)')).status,'error');
  assert.equal((await run('open("a.txt","w").write("ok"); open("b.json","w").write("{}")')).artifacts.length,2);
  assert.equal((await run('x=bytearray(90000000)')).status,'error');
  assert.equal((await run('while True: pass')).status,'timeout');
  assert.equal((await run('while True: pass',true)).status,'cancelled');
  assert.equal((await run(demo)).status,'ok');
}
module.exports=run;
if(require.main===module)test().catch(e=>{console.error(e);process.exitCode=1});
