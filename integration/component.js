;(()=>{
class Operations81 extends HTMLElement{
 connectedCallback(){
  if(this.shadowRoot)return
  const host=this,root81=this.attachShadow({mode:'open'}),job=this.getAttribute('job')||''
  const hosted=typeof location!=='undefined'&&['https://gewerkora-staging.onrender.com','https://gewerkora.com','https://www.gewerkora.com'].includes(location.origin)
  const endpoint=hosted?'https://gewerkora-erp-staging.onrender.com/erp-api':'/erp-api'
  if(!token||!profile||(profile.owner?!ownerSessionReady:!profile.staff_role||!job)){
   root81.textContent='Anmeldung mit ERP-Berechtigung erforderlich.'
   return
  }
  const originalProfile=profile
  let auto161=null,busy161=false
  root81.innerHTML=/*LAYOUT*/
  const signal=(this.controller=new AbortController()).signal
  function valid(){return host.isConnected&&!signal.aborted&&profile===originalProfile&&token&&(!profile?.owner||ownerSessionReady)}
  async function request(op,data={}){
   if(!valid())throw Error('ERP-Sitzung abgelaufen.')
   const res=await fetch(endpoint,{method:'POST',credentials:'omit',cache:'no-store',redirect:'error',signal,headers:{'Content-Type':'application/json',Authorization:'Bearer '+token},body:JSON.stringify({job,op,data})}).catch(()=>{throw Error('Verbindung unterbrochen. Bitte zuerst die Ansicht aktualisieren und den Stand prüfen.')})
   if(!valid())throw Error('ERP-Sitzung geändert.')
   if(res.status===403){root81.querySelector('#inside').hidden=true;throw Error('Freigabe, Testakte oder Sitzung prüfen.')}
   if(!(res.headers.get('content-type')||'').includes('application/json'))throw Error('Der integrierte ERP-Dienst ist nicht erreichbar.')
   const reply=await res.json()
   if(!res.ok||reply.error)throw Error(reply.error||'Vorgang fehlgeschlagen.')
   return reply.ok
  }
  /*CLIENT*/
  function lv81(rows,box){
   const b=e('button','Positionen in den ERP-LV-Entwurf übernehmen')
   b.onclick=()=>{
    const f=document.querySelector('#gw-lv-edit'),body=f?.querySelector('[data-lv-rows]')
    if(!valid()||job!==opsCase||!body||f.dataset.id!==job){$('#error').textContent='Zuerst das Leistungsverzeichnis derselben Akte zur Bearbeitung öffnen.';return}
    if(rows.length+body.children.length>100||!confirm('Positionen an den offenen Entwurf anhängen? Bitte Mengen prüfen und anschließend speichern.'))return
    rows.forEach(x=>body.insertAdjacentHTML('beforeend',gwLvRow({title:String(x.name||''),quantity:String(x.qty||''),unit:String(x.unit||'')})))
    gwLvReindex(f);erpSwitchCaseTab('scope');b.disabled=true;f.scrollIntoView()
   }
   box.append(b)
  }
  const scope=e('div');scope.id='scope';$('#inside').prepend(scope)
  function context81(){
   const x=state.context;scope.replaceChildren()
   scope.append(e('strong',job?x.code+' · '+(x.title||'Testakte'):'Unternehmensweite Testdaten'))
   if(!job&&profile.owner){
    const cycle=e('button',auto161?'TED-Automatik stoppen':'TED alle 10 Min. bei geöffneter Zentrale')
    cycle.onclick=()=>{
     if(auto161){clearInterval(auto161);auto161=null;cycle.textContent='TED alle 10 Min. bei geöffneter Zentrale';return}
     const sync=async()=>{
      if(!valid()||document.hidden||busy161)return
      busy161=true
      try{const data=await request('ted161',{});if(valid())$('#error').textContent='TED aktualisiert · '+data.geprüft+' geprüft. Zum Anzeigen neu laden.'}
      catch(err){clearInterval(auto161);auto161=null;if(valid()){$('#error').textContent=err.message;cycle.textContent='TED-Automatik neu starten'}}
      finally{busy161=false}
     }
     auto161=setInterval(sync,600000);signal.addEventListener('abort',()=>clearInterval(auto161),{once:true})
     cycle.textContent='TED-Automatik stoppen';sync()
    }
    scope.append(cycle)
    for(const [op,title] of [['zoho161','Zoho · Testeingang abrufen'],['ted161','TED · aktuelle Verfahren importieren']]){
     const button=e('button',title)
     button.onclick=async()=>{if(!valid()||button.disabled)return;button.disabled=true;try{await act(op,{})}finally{button.disabled=false}}
     scope.append(button)
    }
   }
   if(job){
    scope.append(e('p',(x.linked?'Verbunden':'Noch nicht verbunden')+' · '+(x.closed?'Geschlossen':(x.steps.proof?'Nachweis erledigt':'Nachweis offen')+' · '+(x.steps.report?'Bericht erledigt':'Bericht offen'))))
    const form=root81.querySelector('form[data-operation=jobs]')
    if(form){
     if(x.linked)form.parentElement.hidden=true
     else{form.previousElementSibling.textContent='ERP-Akte verbinden · fiktiven Rechnungsempfänger prüfen'
      form.elements.namedItem('region').value=x.region;form.elements.namedItem('trade').value=x.sector}
    }
    const area=root81.querySelector('form[data-operation=tender] textarea')
    if(area&&x.positions.length){const b=e('button','ERP-Leistungsverzeichnis einfügen')
     b.onclick=()=>{if(!area.value||confirm('Eingaben ersetzen?'))area.value=x.positions.map(p=>[p.title,p.quantity,p.unit].map(s=>String(s??'').replace(/[;\r\n]/g,' ')).join(';')).join('\n')};scope.append(b)}
    const firm=root81.querySelector('input[name=firm]')
    if(firm)for(const name of x.candidates.filter(Boolean)){
     const b=e('button',name);b.className='secondary';b.onclick=()=>{for(const t of root81.querySelectorAll('input[name=firm]'))t.value=name};scope.append(b)}
   }
   if(state.role==='Inhaber'&&job===opsCase&&job&&!x.closed&&x.linked){
    const summary=['Betriebszentrale · Teststand '+x.code+' · keine externe Aktion']
    const award=state.awards[job]||state.awards[x.code]
    if(award)summary.push('Interne Auswahl '+award.firm+' · '+euro(award.total))
    for(const [n,v] of Object.entries(state.invoice))summary.push('Simulation '+n+' · '+euro(v.total)+' · offen '+euro(v.balance))
    const step=state.invoice&&Object.keys(state.invoice).length?'invoice':'decision'
    const item=gwProcessCurrent?.steps?.find(s=>s.key===step)
    if(summary.length>1&&item?.hash){
     const note=summary.join('\n')
     const b=e('button','Teststand im Prozessleitfaden vermerken')
     b.disabled=gwProcessCurrent.workbench?.notes?.[step]?.note===note||note.length>1500
     b.onclick=()=>{
      if(!valid()||job!==opsCase||!confirm(note+'\nAls internen Nachweis im ERP speichern?'))return
      run(async()=>{
       if(job!==opsCase||!valid())throw Error('error')
       await gwWorkSave({dataset:{id:job}},{step,hash:item.hash,work_action:'note',note})
      })
     };scope.append(b)
    }
   }
   if(state.role==='Inhaber'){const b=e('button','Benutzer & Rechte im ERP');b.className='secondary';b.onclick=()=>{if(valid())run(async()=>{erpOpenApp('r26_people')})};scope.append(b)}
  }
  root81.addEventListener('submit',ev=>ev.stopPropagation())
  root81.addEventListener('click',ev=>ev.stopPropagation())
  $('#login').hidden=true;$('#lock').textContent='Aktualisieren';$('#lock').onclick=()=>act('snapshot')
  $('#error').textContent='Verbindung wird geprüft …'
  
  page=this.getAttribute('page')||'Aufträge'
  if(hosted){
   const status=document.createElement('div')
   status.style.cssText='padding:10px 0;color:#116b61'
   status.setAttribute('role','status')
   const retry=e('button','Verbindung prüfen')
   retry.type='button'
   retry.onclick=refresh
   root81.querySelector('main').prepend(status)
   async function refresh(){
    status.textContent='Betriebszentrale wird geladen. Der erste Start kann etwas dauern …'
    await act('snapshot')
    if(!valid())return
    if($('#inside').hidden||$('#error').textContent){
     status.textContent='Daten konnten nicht geladen werden. '
     status.append(retry)
    }else status.textContent='Verbunden · Oberfläche '+/*UI_VERSION*/+' · API R83 · Testbetrieb'
   }
   $('#lock').onclick=refresh
   refresh()
  }else act('snapshot')
 }
 disconnectedCallback(){this.controller?.abort()}
}
customElements.define('gw-operations81',Operations81)
})()
document.addEventListener('toggle',event=>{
 const d=event.target
 if(!d.open||!d.matches?.('.gw-ops81'))return
 const target=d.querySelector('[data-gw81]')
 if(!target||target.children.length)return
 const panel=document.createElement('gw-operations81')
 panel.setAttribute('job',target.dataset.gw81);target.append(panel)
},true)
