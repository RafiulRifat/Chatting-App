// Node 20+. Only addresses local demo emulators.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
const base='projects/demo-kotha/databases/(default)/documents';
const url='http://127.0.0.1:8086/v1/'+base;
async function user(){
 const res=await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo',{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify({email:randomUUID()+'@example.test',password:randomUUID(),returnSecureToken:true})});
 const {localId:id,idToken:token}=await res.json();
 assert.ok(id&&token);
 return {id,token};
}
const [a,b,c]=await Promise.all([user(),user(),user()]);
const ids=[a.id,b.id].sort();
const room='chat_rooms/'+ids.join('_');
const msg=room+'/messages/abcdefghijklmnopqrst';
const str=stringValue=>({stringValue});
const fields=obj=>Object.fromEntries(Object.entries(obj).map(([k,v])=>[k,typeof v==='string'?str(v):v]));
function write(path,data,time,mask){
 const w={update:{name:base+'/'+path,fields:fields(data)}};
 if(time)w.updateTransforms=[{fieldPath:time,setToServerValue:'REQUEST_TIME'}];
 if(mask)w.updateMask={fieldPaths:mask};
 return w;
}
let count=0;
async function check(who,op,status=200){
 const post=Array.isArray(op);
 const res=await fetch(url+(post?':commit':'/'+op),{method:post?'POST':'GET',headers:{'content-type':'application/json',Authorization:'Bearer '+who.token},body:post?JSON.stringify({writes:op}):undefined});
 const body=await res.json();
 assert.equal(res.status,status,'case '+(count+1)+' '+JSON.stringify(body.error));count++;
}
const send=(from,to,id,body,extra={})=>[
 write(room,{members:{arrayValue:{values:ids.map(str)}},last:id,sender:from.id},'updated',['members','last','sender']),
 write(room+'/messages/'+id,{senderID:from.id,receiverID:to.id,message:body,...extra},'timestamp')];
await check(a,[write('profiles/'+a.id,{name:'Asha'})]);
await check(b,[write('profiles/'+a.id,{name:'Fake'})],403);
await check(a,send(a,b,'abcdefghijklmnopqrst','হ্যালো'));
await check(b,msg);
await check(c,msg,403);
await check(c,room,403);
await check(b,[write(msg,{message:'rewrite',deleted:{booleanValue:false}},'edited',['message','deleted'])],403);
await check(b,[write(room,{seen:{mapValue:{fields:{[b.id]:str('abcdefghijklmnopqrst')}}}},null,['seen.'+b.id])]);
await check(b,[write(msg,{reactions:{mapValue:{fields:{[b.id]:str('👍')}}}},null,['reactions.'+b.id])]);
await check(a,[write(msg,{message:'Edited',deleted:{booleanValue:false}},'edited',['message','deleted'])]);
await check(b,send(b,a,'zyxwvutsrqponmlkjihg','Reply',{reply:'abcdefghijklmnopqrst'}));
await check(a,send(a,b,'empty','   '),403);
await check(a,[write(msg,{message:'',deleted:{booleanValue:true}},'edited',['message','deleted'])]);
await check(b,[write('profiles/'+b.id+'/blocked/'+a.id,{blocked:{booleanValue:true}})]);
await check(a,send(a,b,'blocked','Blocked'),403);
await check(a,'profiles/'+b.id+'/blocked/'+a.id,403);
console.log(count+' Firebase emulator checks passed');