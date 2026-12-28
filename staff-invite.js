(()=>{
async function invoke(op,data={}){
 const res=await fetch(base+'/functions/v1/gw-staff-invite',{method:'POST',headers:{apikey:cfg.publishableKey,'Content-Type':'application/json',...(op==='accept'?{}:{Authorization:'Bearer '+token})},cache:'no-store',body:JSON.stringify({op,data})})
 const v=await res.json()
 if(!res.ok)throw Error(v.error||'Bitte Anmeldung und Authenticator prüfen.')
 return v
}
const options=a=>a.map(v=>'<option>'+esc(v)+'</option>').join('')
const status={prepared:'Wird vorbereitet',sending:'Versand läuft',sent:'Vom Maildienst angenommen',failed:'Versand fehlgeschlagen',unknown:'Versand ungeklärt',accepted:'Angenommen',revoked:'Widerrufen',expired:'Abgelaufen'}
const label=(l,n,t='text')=>'<label>'+l+'<input required name="'+n+'" type="'+t+'" maxlength="'+(t==='email'?254:100)+'" minlength="2"></label>'
class Invites extends HTMLElement{
 connectedCallback(){
 if(!profile?.owner)return
 this.innerHTML=card('Mitarbeiter anlegen','<p>Neue Konten erhalten per E-Mail einen einmaligen Link für 48 Stunden. Die Person vergibt ihr Passwort selbst. Die Auftragsbearbeitung bleibt bis zur Freigabe gesperrt.</p><details><summary class="btn">+ Mitarbeiter einladen</summary><form><div class="grid">'+label('Vor- und Nachname','name')+label('E-Mail für die Anmeldung','email','email')+'<label>Position<select required name="role"><option value="">Bitte auswählen</option>'+options(gwInviteProfiles.roles)+'</select></label><label>Beschäftigung<select name="type">'+options(gwInviteProfiles.types)+'</select></label>'+label('Abteilung','department')+label('Team','team')+'</div><p>Die Position übernimmt die empfohlenen Rechte. Der Sichtbereich startet mit eigenen Zuweisungen. Leitungsrechte erteilst du separat.</p><label><input required type="checkbox"> Testadresse geprüft. Eine echte Einladungsmail an diese Adresse senden.</label><button type="submit">Einladung per E-Mail senden</button></form></details><p role="status"></p><details open><summary>Einladungen</summary><div data-items></div><button type="button" data-invite="list">Aktualisieren</button></details>')
 this.onsubmit=e=>{e.preventDefault();e.stopPropagation();const {email,name,role,type,department,team}=Object.fromEntries(new FormData(e.target));this.action('send',{email,name,cfg:{role,type,department,team,rights:gwInviteProfiles.recommend(role)}})}
 this.onclick=e=>{const el=e.target.closest('[data-invite]');if(!el)return;e.stopPropagation();let op=el.dataset.invite;if(op!=='list'&&!confirm(op==='resend'?'Alten Link sperren und eine neue Einladung an '+el.dataset.email+' senden?':'Einladung für '+el.dataset.email+' widerrufen?'))return;this.action(op,{id:el.dataset.id})}
 this.action('list')
 }
 async action(op,data){
 if(this.pending)return
 this.pending=true
 const msg=this.querySelector('[role=status]'),buttons=this.querySelectorAll('button')
 buttons.forEach(b=>b.disabled=true);msg.textContent='Bitte warten …'
 try{
 if(op!=='list'){await invoke(op,data);if(op==='send'){this.querySelector('form').reset();this.querySelector('details').open=false}}
 msg.textContent=op==='list'?'':op==='revoke'?'Link widerrufen.':'Einladung vom Maildienst angenommen. Die Zustellung ist noch nicht bestätigt.'
 const items=await invoke('list')
 this.querySelector('[data-items]').innerHTML=items.map(x=>{
 const actions=['revoked','accepted'].includes(x.status)?'':['resend','revoke'].map(a=>'<button type="button" data-invite="'+a+'" data-id="'+esc(x.id)+'" data-email="'+esc(x.email)+'">'+(a==='resend'?'Erneut senden':'Widerrufen')+'</button>').join('')
 return '<article><strong>'+esc(x.display_name)+' · '+esc(x.position_name)+'</strong><p>'+esc(x.email)+' · '+esc(status[x.status])+(actions?' · Linkfrist '+esc(new Date(x.expires_at).toLocaleString('de-DE',{timeZone:'Europe/Berlin'})):'')+'</p>'+actions+'</article>'
 }).join('')||'<p>Noch keine Einladungen.</p>'
 }catch(e){msg.textContent=(e.message==='Konto vorhanden'?'Konto vorhanden. Unter Mitarbeiter ein bestätigtes Konto zuordnen.':e.message)+' Bitte vor erneutem Versand die Liste aktualisieren.'}
 finally{this.pending=false;buttons.forEach(b=>b.disabled=false)}
 }
}
class Accept extends HTMLElement{
 connectedCallback(){
 if(!/^[a-f0-9]{64}$/.test(gwInviteCode)){this.innerHTML=card('Link ungültig','Bitte öffne die vollständige Einladung aus deiner E-Mail.');return}
 this.innerHTML=card('Willkommen bei Gewerkora','<p>Lege dein persönliches Passwort für dein Mitarbeiterkonto fest. Die Einladung ist einmalig gültig. Bitte verwende in dieser Testumgebung nur Testdaten.</p><form><label>Neues Passwort · mindestens 12 Zeichen<input name="password" type="password" autocomplete="new-password" minlength="12" maxlength="72" required></label><label>Passwort wiederholen<input name="repeat" type="password" autocomplete="new-password" minlength="12" maxlength="72" required></label><button type="submit">Passwort festlegen und Einladung annehmen</button></form><p role="status"></p>')
 this.onsubmit=async e=>{e.preventDefault();e.stopPropagation()
 const f=e.target,msg=this.querySelector('[role=status]'),btn=f.querySelector('button'),password=f.elements.password.value
 if(btn.disabled)return
 if(password!==f.elements.repeat.value){msg.textContent='Die Passwörter stimmen nicht überein.';return}
 btn.disabled=true;msg.textContent='Konto wird eingerichtet …'
 try{const res=await invoke('accept',{code:gwInviteCode,password});if(!res.accepted)throw Error('Zuordnung prüfen lassen.')
 gwInviteCode='';f.reset();this.innerHTML=card('Dein Konto ist eingerichtet','<p>Melde dich mit der eingeladenen E-Mail-Adresse und deinem Passwort an. Öffne anschließend Einarbeitung.</p>')+loginForm(false);view='login';this.onsubmit=null
 }catch(err){msg.textContent=err.message;btn.disabled=false}}
 }
}
customElements.define('gw-invites',Invites)
customElements.define('gw-accept',Accept)
})();
