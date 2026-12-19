// Synthetic requests only. Requires the temporary, account-restricted Worker.
// No automatic retry of a paid attempt. Stop on unexpected identity or quota.
import fs from 'node:fs';
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {setTimeout as wait} from 'node:timers/promises';
import {homedir} from 'node:os';
const models=process.argv.slice(2);
if (models.length!==3 || new Set(models).size!==3 || !models.every(m=>['gpt-6-luna','gpt-6.1-terra','gpt-6.2-sol','gpt-6.3-astra'].includes(m))) throw Error('Select three approved models');
const token=fs.readFileSync(homedir()+'/.river-private/river-evaluation.txt','utf8').trim();
const file='responses.jsonl';
const existing=fs.existsSync(file)?fs.readFileSync(file,'utf8').trim().split('\n').filter(Boolean).map(JSON.parse):[];
const done=new Map(existing.map(x=>[x.id+x.model,x]));
const digest=s=>createHash('sha256').update(s).digest('hex');
function load(){
 const scenes=execFileSync('python3',['cases.py']);
 return JSON.parse(execFileSync((process.env.TMPDIR||'/tmp')+'/river-benchmark',{input:scenes,maxBuffer:4e6}));
}
let count=0,failed=false;
const running=new Set();
async function ask(id,model,body,hash){
 const started=Date.now();
 const res=await fetch('https://river-proxy.river-proxy.workers.dev/plan',{method:'POST',redirect:'error',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json','X-River-Benchmark':model},body,signal:AbortSignal.timeout(100000)});
 const raw=await res.text();
 if(!res.ok || res.headers.get('X-River-Model')!==model)throw Error(id+' '+model+' status '+res.status+' or missing model confirmation');
 const usage=JSON.parse(res.headers.get('X-River-Usage'));
 if(!Number.isInteger(usage?.output)||!Number.isInteger(usage?.input))throw Error('Missing usage');
 const row={id,model,started,ms:Date.now()-started,hash,usage,raw};
 fs.appendFileSync(file,JSON.stringify(row)+'\n',{mode:0o600});
 done.set(id+model,row);
 if(done.size%15===0 || done.size<4)console.log(done.size,id,model,row.ms);
}
let last=Math.max(0,...existing.map(x=>x.started));
for(;;){
 const inputs=load();
 if(inputs.length!==100)throw Error('Too many scenarios');
 outer:for(const [i,{id,...fields}] of inputs.entries()){
  const body=JSON.stringify({systemPrompt:fields.systemPrompt,brainDump:fields.brainDump}),hash=digest(body);
  const reversed=digest(JSON.stringify({brainDump:fields.brainDump,systemPrompt:fields.systemPrompt}));
  for(let k=0;k<3;k++){
   const model=models[(i+k)%3],previous=done.get(id+model);
   if(previous){if(previous.hash!==hash && previous.hash!==reversed)throw Error('Changed input '+id);continue;}
   if(process.env.VERIFY_ONLY) continue;
   while(running.size>=9)await Promise.race(running);
   await wait(Math.max(0,last+1450-Date.now()));
   if(failed)break outer;
   last=Date.now();
   let p=ask(id,model,body,hash).catch(e=>{failed=true;console.error(e.message)}).finally(()=>running.delete(p));
   running.add(p);
   if(++count===3 && !existing.length) await Promise.all(running);
  }
 }
 await Promise.all(running);
 if(failed)process.exit(1);
 break;
}
