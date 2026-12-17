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
const incoming='calls/'+b.id;
const offer={key:'abcdefghijabcdefghij',state:'ringing',from:a.id,video:{booleanValue:true},offer:'example'};
await check(c,[write(incoming,offer,'at')],403);
await check(a,[write(incoming,offer,'at')]);
await check(b,incoming);
await check(c,incoming,403);
const answer=write(incoming,{state:'accepted',answer:'test'},null,['state','answer']);
await check(a,[answer],403);
await check(c,[answer],403);
await check(b,[answer]);
await check(a,[write(incoming,{state:'ended'},null,['state','offer','answer'])]);
await check(c,msg,403);
await check(c,room,403);
const fileId='kkkkkkkkkkkkkkkkkkkk',file=room+'/files/'+fileId;
const blob={bytes:{bytesValue:'YWJj'}};
const video=[...send(a,b,fileId,'Video',{kind:'video',parts:{integerValue:'2'}}),write(file,blob)];
await check(a,[...video,write(file+'/parts/2',blob)],403);
await check(a,[...video,write(file+'/parts/1',blob)]);
await check(b,file+'/parts/1');
await check(c,file+'/parts/1',403);
await check(b,[write(file+'/parts/1',blob)],403);
const story='profiles/'+a.id+'/status/current';
await check(a,[write(story,{kind:'video',text:'Video',...blob},'created')]);
await check(b,story);
await check(c,[write(story,{text:'overwrite'},'created')],403);
await check(b,[write(msg,{message:'rewrite',deleted:{booleanValue:false}},'edited',['message','deleted'])],403);
await check(b,[write(room,{seen:{mapValue:{fields:{[b.id]:str(fileId)}}}},null,['seen.`'+b.id+'`'])]);
await check(b,[write(msg,{reactions:{mapValue:{fields:{[b.id]:str('👍')}}}},null,['reactions.`'+b.id+'`'])]);
await check(a,[write(msg,{message:'Edited',deleted:{booleanValue:false}},'edited',['message','deleted'])]);
await check(b,send(b,a,'zyxwvutsrqponmlkjihg','Reply',{reply:'abcdefghijklmnopqrst'}));
await check(a,send(a,b,'empty','   '),403);
await check(a,[write(msg,{message:'',deleted:{booleanValue:true}},'edited',['message','deleted'])]);
await check(b,[write('profiles/'+b.id+'/blocked/'+a.id,{blocked:{booleanValue:true}})]);
await check(a,send(a,b,'blocked','Blocked'),403);
await check(b,story,403);
await check(a,[write(incoming,offer,'at')],403);
await check(a,'profiles/'+b.id+'/blocked/'+a.id,403);
const group='chat_rooms/g-'+randomUUID().replaceAll('-','').slice(0,20);
const members=(...people)=>({arrayValue:{values:people.map(x=>str(x.id))}});
await check(a,[write(group,{members:members(a),owner:a.id,title:'Studio'},'updated')]);
await check(c,group,403);
await check(b,[write(group,{members:members(a,b)},null,['members'])]);
await check(b,[write(group,{title:'hijack'},null,['title'])],403);
const mid='12345678901234567890';
const media=group+'/files/'+mid;
const post=group+'/messages/'+mid;
await check(b,[
 write(group,{last:mid,sender:b.id},'updated',['last','sender']),
 write(post,{message:'Photo',kind:'photo',senderID:b.id,receiverID:group.split('/')[1]},'timestamp'),
 write(media,{bytes:{bytesValue:'YWJj'}})
]);
await check(a,media);
await check(c,media,403);
await check(c,post,403);
const exclusion=group+'/excluded/'+b.id;
const ban=write(exclusion,{},'at');
const remove=write(group,{members:members(a)},null,['members']);
await check(b,[remove,ban],403);
await check(a,[ban],403);
await check(a,[remove,ban]);
await check(b,[write(group,{members:members(a,b)},null,['members'])],403);
await check(c,exclusion,403);
await check(a,exclusion);
await check(b,[{delete:base+'/'+exclusion}],403);
await check(a,[{delete:base+'/'+exclusion}]);
await check(b,post,403);
await check(a,[write('profiles/'+a.id+'/status/current',{text:'Update'},'created')]);
await check(c,'profiles/'+a.id+'/status/current');
await check(b,'profiles/'+a.id+'/status/current',403);
const handle='demo'+a.id.slice(0,9).toLowerCase();
await check(a,[write('handles/'+handle,{uid:a.id}),write('profiles/'+a.id,{name:'Asha',handle})]);
await check(b,[write('profiles/'+b.id,{name:'Sami',handle})],403);
await check(a,[write('profiles/'+a.id+'/preferences/inbox',{test:'ok'})]);
await check(c,'profiles/'+a.id+'/preferences/inbox',403);
await check(a,[write('reports/'+a.id,{author:a.id,subject:b.id,reason:'Spam',excerpt:'Example'},'created')]);
await check(c,'reports/'+a.id,403);
await check(a,'profiles/'+a.id+'/invites');
await check(b,'profiles/'+a.id+'/invites',403);
await check(a,[write(room,{delivered:{mapValue:{fields:{[a.id]:str('zyxwvutsrqponmlkjihg')}}}},null,['delivered.\u0060'+a.id+'\u0060'])]);
await check(b,[write(room,{delivered:{mapValue:{fields:{[a.id]:str('bad')}}}},null,['delivered.\u0060'+a.id+'\u0060'])],403);
await check(a,[write('deletion_requests/'+a.id,{},'at')]);
await check(b,'deletion_requests/'+a.id,403);
await check(b,[write('deletion_requests/'+c.id,{},'at')],403);
await check(b,[write('profiles/'+b.id,{name:'Sami',photo:{bytesValue:'YWJj'}})]);
await check(b,[write('profiles/'+b.id,{name:'Sami',photo:{bytesValue:Buffer.alloc(16385).toString('base64')}})],403);
const token='x'.repeat(80);
await check(a,[write('devices/'+a.id,{token})]);
await check(b,'devices/'+a.id,403);
await check(c,[write('devices/'+a.id,{token})],403);
await check(b,[write('operations/worker',{},'at')],403);
await check(a,[write('erase_jobs/'+b.id,{confirm:{booleanValue:true}},'at')],403);
await check(a,[write('erase_jobs/'+a.id,{confirm:{booleanValue:true}},'at')],403);
console.log(count+' Firebase emulator checks passed');
