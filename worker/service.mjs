import {FieldValue} from 'firebase-admin/firestore';

export async function notify(db,room,send) {
 const {members,last,sender,seen={}}=room.data();
 if(!last||!sender||!members.includes(sender))return;
 const group=room.id.startsWith('g-');
 for(const uid of members){
  if(uid===sender||seen[uid]===last)continue;
  const devices=db.doc('devices/'+uid);
  const device=await devices.get();
  if(!device.exists)continue;
  const prefs=await db.doc('profiles/'+uid+'/preferences/inbox').get();
  if(prefs.get('mute')?.includes(group?room.id:sender))continue;
  if(!group && ((await db.doc('profiles/'+uid+'/blocked/'+sender).get()).exists||
   (await db.doc('profiles/'+sender+'/blocked/'+uid).get()).exists))continue;
  try{
   await send({token:device.get('token'),notification:{title:'Kotha Barta',body:'New message'},android:{notification:{tag:room.id}}});
  }catch(e){
   if(e.code==='messaging/registration-token-not-registered')await devices.delete({lastUpdateTime:device.updateTime});
   else throw e;
  }
 }
}

// Only a fresh explicit erase job authorizes deletion. Manual support requests are separate.
export async function erase(db,auth,job){
 const uid=job.id;
 if(!/^[a-zA-Z0-9]{1,128}$/.test(uid)||job.ref.parent.id!=='erase_jobs'||job.get('confirm')!==true)throw Error('Invalid job');
 const profile=db.doc('profiles/'+uid);
 try{await auth.updateUser(uid,{disabled:true});}catch(e){if(e.code!=='auth/user-not-found')throw e;}
 const handle=(await profile.get()).get('handle');
 if(handle)await db.runTransaction(async t=>{
  const h=await t.get(db.doc('handles/'+handle));
  if(h.get('uid')===uid)t.delete(h.ref);
 });
 for(const room of (await db.collection('chat_rooms').where('members','array-contains',uid).get()).docs){
  const ref=room.ref;
  for(const m of (await ref.collection('messages').where('senderID','==',uid).get()).docs){
   if(m.get('kind'))await db.recursiveDelete(ref.collection('files').doc(m.id));
   await m.ref.update({deleted:true,message:'',edited:FieldValue.serverTimestamp()});
  }
  await ref.collection('typing').doc(uid).delete();
  if(room.id.startsWith('g-'))await db.runTransaction(async t=>{
   const current=await t.get(ref);
   if(!current.exists)return;
   const members=current.get('members').filter(x=>x!==uid);
   // Preserve other people's history, including in abandoned groups.
   t.update(ref,{members,...(current.get('owner')===uid?{owner:members[0]??null}:{})});
  });
 }
 for(const c of (await db.collection('calls').where('from','==',uid).get()).docs)await c.ref.delete({lastUpdateTime:c.updateTime});
 for(const path of ['devices','calls','deletion_requests'])await db.doc(path+'/'+uid).delete();
 await db.recursiveDelete(profile);
 try{await auth.deleteUser(uid);}catch(e){if(e.code!=='auth/user-not-found')throw e;}
 await job.ref.delete();
}
