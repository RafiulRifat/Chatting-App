import {initializeApp} from 'firebase-admin/app';
import {getFirestore,FieldValue,Timestamp} from 'firebase-admin/firestore';
import {getAuth} from 'firebase-admin/auth';
import {getMessaging} from 'firebase-admin/messaging';
import {notify,erase} from './service.mjs';

if(process.env.KB_PROJECT!=='kotha-barta-rafiul79')throw Error('Set KB_PROJECT to the intended project');
initializeApp({projectId:process.env.KB_PROJECT});
const db=getFirestore(), auth=getAuth();
const uid=process.argv[3];
if(process.argv[2]==='grant-reviewer'){
 const user=await auth.getUser(uid);
 if(!user.emailVerified||user.disabled)throw Error('Verified active account required');
 await auth.setCustomUserClaims(uid,{...user.customClaims,moderator:true});
 console.log('Reviewer enabled. Sign in again.');
}else{
 const started=Timestamp.now();
 const fail=e=>{console.error('Worker error',e.code);process.exit(1);};
 db.collection('erase_jobs').onSnapshot(s=>{
  for(const j of s.docChanges())if(j.type==='added')erase(db,auth,j.doc).catch(fail);
 },fail);
 const last=new Map();
 db.collection('chat_rooms').where('updated','>',started).onSnapshot(s=>{
  for(const c of s.docChanges()){
   if(c.type==='removed'||!c.doc.get('last')||last.get(c.doc.id)===c.doc.get('last'))continue;
   last.set(c.doc.id,c.doc.get('last'));
   notify(db,c.doc,message=>getMessaging().send(message)).catch(e=>console.error('Push failed',e.code));
  }
 },fail);
 const beat=()=>db.doc('operations/worker').set({at:FieldValue.serverTimestamp()}).catch(fail);
 await beat();
 setInterval(beat,120000);
}
