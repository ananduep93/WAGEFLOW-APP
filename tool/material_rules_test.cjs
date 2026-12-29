// Run with the Firestore emulator and @firebase/rules-unit-testing, never live data.
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,setDoc,collection,getDoc,getDocs,deleteDoc,updateDoc,runTransaction}=require('firebase/firestore');
const fs=require('node:fs');
async function main(){
  if(!process.env.FIRESTORE_EMULATOR_HOST)throw new Error('Start the local emulator first');
  const env=await initializeTestEnvironment({projectId:'demo-kooli',firestore:{rules:fs.readFileSync('firestore.rules','utf8')}});
  try{
    await env.withSecurityRulesDisabled(async(ctx)=>{
      const db=ctx.firestore();
      for(const uid of ['a','b','worker'])await setDoc(doc(db,'users',uid),{role:uid==='worker'?'worker':'owner'});
      for(const uid of ['a','b'])await setDoc(doc(db,'projects',uid),{businessId:uid});
    });
    const owner=env.authenticatedContext('a').firestore();
    const path='material_expenses/a/items';
    const entry=doc(owner,path,'e');
    const data={item:'Cement',amountPaise:10000,projectId:'a',date:'2026-01-02',note:'',revision:1};
    await assertSucceeds(runTransaction(owner,async tx=>{
      await tx.get(doc(owner,'projects/a'));
      await tx.get(entry);
      tx.set(entry,data);
    }));
    await assertSucceeds(getDocs(collection(owner,path)));
    await assertSucceeds(updateDoc(entry,{amountPaise:15000,revision:2}));
    await assertFails(updateDoc(entry,{amountPaise:8000,revision:2}));
    await assertFails(setDoc(doc(owner,path,'zero'),{...data,amountPaise:0}));
    await assertFails(setDoc(doc(owner,path,'foreign'),{...data,projectId:'b'}));
    const worker=env.authenticatedContext('worker').firestore();
    const guest=env.unauthenticatedContext().firestore();
    for(const db of [guest,worker,env.authenticatedContext('b').firestore()]){
      await assertFails(getDoc(doc(db,path,'e')));
      await assertFails(getDocs(collection(db,path)));
      await assertFails(setDoc(doc(db,path,'extra'),data));
      await assertFails(updateDoc(doc(db,path,'e'),{revision:3}));
      await assertFails(deleteDoc(doc(db,path,'e')));
    }
    await assertFails(getDocs(collection(worker,'material_expenses/worker/items')));
    await assertFails(setDoc(doc(guest,'material_expenses/a'),{}));
    await assertSucceeds(deleteDoc(entry));
    console.log('Material expense access tests passed');
  }finally{await env.cleanup();}
}
main().catch(e=>{console.error(e);process.exitCode=1;});
