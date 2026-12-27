// Guard every legacy boundary; stop the build when a dependent flow changes.
export function intake530(input,ui){
 let src=input.toString()
 function change(before,after){
  if(src.split(before).length!==2)throw Error('R530 anchor: '+before.slice(0,90))
  src=src.replace(before,()=>after)
 }
 function part(begin,end){
  const i=src.indexOf(begin),j=src.indexOf(end,i+1)
  if(i<0||j<=i)throw Error('R530 missing '+begin)
  return src.slice(i,j)
 }
 // A public pilot release may exist independently. The public R530 form stays in test mode.
 change("async function loadPilotIntake(){try{", "async function loadPilotIntake(){if(!gwPrivateAccess){pilotIntakeStatus={enabled:false,revision:'0',privacy_notice:''};return}try{")
 const transport=part('if(gwPrivateAccess&&(token||!pilotGuest()))throw', 'if(!requestReceipt?.text)gwFunnel')
  .replace("else if(p.guest_code){", "else if(preview){requestReceipt={text}}else if(p.guest_code){")
 change(part('function restoredRequest(){','function showReceipt(){'),ui.replace('/* ORIGINAL_TRANSPORT */',()=>transport)+'\n')
 change(part("if(action==='restored_step'||action==='restored_sos')","if(action==='catalog_search')"),
  "if(action==='restored_step'||action==='restored_sos')return submit530(f,d);")
 change(part("if(action==='guest_track')","if(action==='contact_preview')"),"if(action==='guest_track')return track530(f,d,true);")
 change(part("if(action==='track_restored')","if(action==='restored_step'"),"if(action==='track_restored')return track530(f,d,false);")
 change("kind='request'){publicTestKey=", "kind='request'){reset530();publicTestKey=")
 change("if(cfg.cloud&&view==='receipt'){showReceipt();return}","if(cfg.cloud&&view==='receipt'){showReceipt();receipt530();return}")
 change("if(cfg.cloud&&view==='track'){restoredTrack();return}",`if(cfg.cloud&&view==='track'){
  restoredTrack();a.insertAdjacentHTML('beforeend',progress530(pending530.status));return}`)
 change("catch(e){if(token&&profile?.owner&&cfg.cloud&&!ownerSessionReady)", "catch(e){if(e.message==='intake530'){$('#notice').textContent='';return}if(token&&profile?.owner&&cfg.cloud&&!ownerSessionReady)")
 change("async function render(){",`async function render(){
 if(view!=='track'){pending530.status=null;guestStatusResult=''}
 if(view!=='request'&&view!=='receipt'){
  if(pending530.files.length||pending530.reading||pending530.retry)reset530()
  projectDraft={};publicTestKey='';publicTestPayload=''
 }`)
 change("'<gw-hub job=\"'+esc(j.id)+'\"></gw-hub>'","'<gw-hub job=\"'+esc(j.id)+'\"></gw-hub><gw-inbox530 job=\"'+esc(j.id)+'\"></gw-inbox530>'")
 return Buffer.from(src)
}
