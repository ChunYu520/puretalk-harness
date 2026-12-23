// All filesystem objects live in one invocation. No host paths, environment, JS FFI or sockets.
function pythonWorker() {
  self.onmessage = async ({data}) => {
    const started = performance.now();
    const enc = new TextEncoder(), dec = new TextDecoder();
    const encode = s => enc.encode(s+'\0');
    const args = ['python','-I','-S','-B','-u','-X','utf8','-c',data.source].map(encode);
    const MAX_FILE = 256*1024, MAX_LOG = 16384;
    const file = (bytes, writable=false) => ({bytes,size:bytes.length,writable});
    const outputs = new Map();
    let total=0;
    const files = new Map([['usr/local/lib/python312.zip',file(data.zip)]]);
    if (data.csv) files.set('input.csv',file(data.csv));
    const fds = new Map();
    let memory, logLen=0, exitCode=0, reason='', peak=0, active=false;
    const logs = new Uint8Array(MAX_LOG);
    let nextUpdate=0, sent=0, updates=0;
    const cleanLog=()=>dec.decode(logs.subarray(0,logLen)).replace(/^Could not find platform independent libraries <prefix>\nCould not find platform dependent libraries <exec_prefix>\n/,'');
    const view = () => new DataView(memory.buffer);
    const bytes = (p,n) => new Uint8Array(memory.buffer,p>>>0,n>>>0);
    const u32 = (p,v) => view().setUint32(p,v,true);
    const u64 = (p,v) => view().setBigUint64(p,BigInt(v),true);
    const read = p => view().getUint32(p,true);
    const denied = () => 76; // ENOTCAPABLE
    const fail = msg => { reason=msg; throw new Error(msg); };
    function path(fd,p,n) {
      if(fd!==3 || n<1 || n>96) return '';
      return dec.decode(bytes(p,n)).replace(/^\.\//,'');
    }
    function stat(ptr,type,size) {
      bytes(ptr,64).fill(0);
      u64(ptr,1);u64(ptr+8,1);u32(ptr+16,type);u64(ptr+24,1);u64(ptr+32,size);
      return 0;
    }
    function io(fd,vec,count,out,write,offset) {
      const ref=fds.get(fd);
      if (fd===0 && !write) {u32(out,0);return 0;}
      const stream=write && (fd===1||fd===2);
      if (!stream && (!ref || (write && !ref.canWrite))) return 8;
      if (count<0 || count>1024) return 28;
      let pos=offset===undefined ? ref?.pos||0 : Number(offset), done=0;
      if (!Number.isSafeInteger(pos)||pos<0) return 28;
      for(let i=0;i<count;i++) {
        const buf=bytes(read(vec+i*8),read(vec+i*8+4));
        if(stream) {
          if(logLen+buf.length>MAX_LOG) fail('日志超过 16 KiB');
          logs.set(buf,logLen);logLen+=buf.length;done+=buf.length;
          if(data.live && (updates<16 || ((logs[logLen-1]===10 || logLen-sent>=256) && performance.now()>=nextUpdate))){
            const output=cleanLog();
            if(output && !output.startsWith('Could not find platform independent libraries')){
              self.postMessage({progress:output});
              updates++;sent=logLen;nextUpdate=performance.now()+80;
            }
          }
        } else if(write) {
          const growth=Math.max(0,pos+buf.length-ref.f.size);
          if(total+growth>MAX_FILE) fail('产物总计超过 256 KiB');
          total+=growth;
          ref.f.bytes.set(buf,pos);pos+=buf.length;done+=buf.length;
          ref.f.size=Math.max(pos,ref.f.size);
        } else {
          const n=Math.max(0,Math.min(ref.f.size-pos,buf.length));
          buf.set(ref.f.bytes.subarray(pos,pos+n));pos+=n;done+=n;
          if(n<buf.length) break;
        }
      }
      if(ref && offset===undefined) ref.pos=pos;
      u32(out,done);return 0;
    }
    const wasi = {
      args_sizes_get(a,b){u32(a,args.length);u32(b,args.reduce((n,x)=>n+x.length,0));return 0;},
      args_get(a,b){for(const s of args){u32(a,b);bytes(b,s.length).set(s);b+=s.length;a+=4;}return 0;},
      environ_sizes_get(a,b){u32(a,0);u32(b,0);return 0;},environ_get:()=>0,
      clock_time_get(id,prec,p){u64(p,BigInt(id===0?Date.now():Math.floor(performance.now()))*1000000n);return 0;},
      clock_res_get(id,p){u64(p,1000000);return 0;},
      random_get(p,n){if(n<0||n>65536)return 28;crypto.getRandomValues(bytes(p,n));return 0;},
      fd_prestat_get(fd,p){if(fd!==3)return 8;u32(p,0);u32(p+4,1);return 0;},
      fd_prestat_dir_name(fd,p,n){if(fd!==3||n!==1)return 8;bytes(p,1)[0]=47;return 0;},
      fd_fdstat_get(fd,p){
        if(fd>3 && !fds.has(fd))return 8;
        bytes(p,24).fill(0);u32(p,fd===3?3:fd<3?2:4);
        u64(p+8,fd===0?2:fd<3?64:fd===3?0x1fffffff:fds.get(fd).canWrite?0x60006e:0x200026);
        u64(p+16,fd===3?0x1fffffff:0);return 0;
      },
      fd_filestat_get(fd,p){const f=fds.get(fd)?.f;return f?stat(p,4,f.size):fd<=3?stat(p,fd===3?3:2,0):8;},
      path_filestat_get(fd,flags,p,n,out){
        const name=path(fd,p,n), f=files.get(name);
        if(f)return stat(out,4,f.size);
        if(['.','usr','usr/local','usr/local/lib','usr/local/lib/python3.12'].includes(name))return stat(out,3,0);
        return 44;
      },
      path_open(fd,flags,p,n,of,rights,inherit,ff,out) {
        const name=path(fd,p,n);
        let f=files.get(name);
        if(!f && (of&1) && /^[a-zA-Z0-9_\u4e00-\u9fff-]{1,48}\.(csv|txt|json)$/.test(name) &&
          name.toLowerCase()!=='input.csv') {
          if(outputs.size>=4) fail('产物超过 4 个');
          f=file(new Uint8Array(MAX_FILE),true);
          f.size=0;files.set(name,f);outputs.set(name,f);
        }
        else if(f && (of&5)===5)return 20;
        if(!f)return 44;
        const canWrite=!!(rights&64n);
        if(!f.writable && (canWrite || (of&9))) return 76;
        if(of&8){total-=f.size;f.size=0;f.bytes.fill(0);}
        if(fds.size>=32)return 33;
        let id=4;while(fds.has(id))id++;
        fds.set(id,{f,canWrite,pos:ff&1?f.size:0});u32(out,id);return 0;
      },
      fd_read:(f,p,n,o)=>io(f,p,n,o,false),fd_write:(f,p,n,o)=>io(f,p,n,o,true),
      fd_pread:(f,p,n,a,o)=>io(f,p,n,o,false,a),fd_pwrite:(f,p,n,a,o)=>io(f,p,n,o,true,a),
      fd_seek(fd,off,whence,p){
        const ref=fds.get(fd);if(!ref)return 70;
        const pos=Number(off)+(whence===2?ref.f.size:whence===1?ref.pos:0);
        if(!Number.isSafeInteger(pos)||pos<0)return 28;
        ref.pos=pos;u64(p,pos);return 0;
      },
      fd_tell(fd,p){return wasi.fd_seek(fd,0n,1,p);},
      fd_close(fd){return fds.delete(fd)||fd<3?0:8;},
      fd_sync:()=>0,fd_datasync:()=>0,fd_advise:()=>0,sched_yield:()=>0,
      proc_exit(code){exitCode=code;throw null;}
    };
    try {
      const mod=await WebAssembly.compile(data.wasm);
      for(const item of WebAssembly.Module.imports(mod)){
        if(item.module!=='wasi_snapshot_preview1'||item.kind!=='function')fail('运行时接口不兼容');
        if(!Object.hasOwn(wasi,item.name))wasi[item.name]=denied;
      }
      const instance=await WebAssembly.instantiate(mod,{wasi_snapshot_preview1:wasi});
      memory=instance.exports.memory;
      active=true;
      self.postMessage({started:true});
      instance.exports._start();
    } catch(e) {
      if(e!==null){exitCode=1;reason=reason||(active?'Python 运行中断或内存不足':'当前设备无法加载受限 Python');}
    }
    peak=memory?.buffer.byteLength||0;
    const log=cleanLog();
    if(exitCode && /ModuleNotFoundError/.test(log))reason='仅支持内置标准库，不能安装第三方包';
    const artifacts=[];
    if(!exitCode && !reason) for(const [name,f] of outputs) artifacts.push({name,bytes:f.bytes.slice(0,f.size)});
    const artifact=artifacts.find(f=>f.name==='summary.csv')?.bytes;
    self.postMessage({status:exitCode||reason?'error':'ok',log,reason,artifact,artifacts,peak,ms:Math.round(performance.now()-started)});
  };
}
