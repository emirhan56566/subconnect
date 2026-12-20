const trades27=[
 ['Welche Wände und Decken mit welchen Maßen sind geplant?','Baustoff, Statik und Planstand','Ist ein Kran erforderlich?','Standort und Traglast klären'],
 ['Welche Wand- oder Deckenflächen sind vorgesehen?','Beplankung, Dämmung und Brandschutz','Sind Türen oder Einbauteile vorgesehen?','Anzahl, Maße und Verstärkung'],
 ['Wie viele m² innen und außen sollen gestrichen werden?','Untergrund, Vorarbeiten, Farbton, Qualitätsstufe und Materialstellung','Ist ein Gerüst nötig?','Arbeitshöhe, Standfläche und Bereitstellung'],
 ['Welche Flächen und Belagsformate sind geplant?','Untergrund, Verlegemuster, Übergänge und Sockel','Ist ein Nassraum dabei?','Abdichtung und Gefälle'],
 ['Welche Räume und wie viele Anschlüsse sind betroffen?','Bestandsanlage, Schaltplan und gewünschte Ausstattung','Muss die Verteilung erneuert werden?','Platz, Zähler und vorhandene Dokumentation'],
 ['Welche Anlagen oder Sanitärobjekte sollen erneuert werden?','Leitungswege, Anschlüsse und vorhandene Technik','Bleibt die Immobilie bewohnt?','Abschaltzeiten und Übergangsversorgung'],
 ['Welche Räume und welches Raumvolumen sind betroffen?','Gerätestandorte, Luftführung und Schallschutz','Ist eine Außeneinheit vorgesehen?','Aufstellort und Zugänglichkeit'],
 ['Wie lang und tief ist die Trasse?','Bodenart, Oberfläche, Leitungspläne und Hausanschlüsse','Ist öffentlicher Verkehrsraum betroffen?','Genehmigungen und Verkehrsführung klären'],
 ['Welche Dachfläche und Ausrichtung stehen zur Verfügung?','Verschattung, Dachdeckung, Zählerplatz und Verbrauch','Ist ein Speicher gewünscht?','Gewünschte Kapazität und Standort'],
 ['Welche Dach- oder Fassadenfläche ist betroffen?','Material, Neigung, Dämmung und Zustand','Gibt es bereits Schäden?','Schadstellen, Fotos und Dringlichkeit'],
 ['Welche Fassadenlänge, Arbeitshöhe und Standzeit?','Lastklasse, Zugang und Untergrund','Muss ein Gehweg überbrückt werden?','Breite und erforderliche Freigaben'],
 ['Welche Flächen und Intervalle werden benötigt?','Bodenarten, Sanitärbereiche und Zeitfenster','Ist eine Schlüsselübergabe erforderlich?','Übergabeprotokoll und Ansprechpartner'],
 ['Wie viele Gebäude und Einheiten werden betreut?','Turnus, Kontrollumfang und Erreichbarkeit','Ist Winterdienst gewünscht?','Flächen und Einsatzzeiten'],
 ['Seit wann besteht der Schaden und wo?','Feuchtestellen, betroffene Räume und bisherige Maßnahmen','Ist die Ursache bereits behoben?','Nachweis, Trocknungsumfang und Messprotokoll'],
 ['Welche Bauteile und welche Bauabschnitte sind betroffen?','Baujahr, Zustand und gewünschter Zielzustand','Wird während der Arbeiten weiter genutzt?','Staubschutz und Bauabschnitte'],
 ['Was wird entfernt und in welcher Menge?','Zufahrt, Container und Entsorgung','Gibt es Hinweise auf Schadstoffe?','Erkundung und Freigabe durch Fachkundige abwarten'],
 ['Wie groß ist die Fläche und wie ist sie zugänglich?','Boden, Bepflanzung, Pflaster und Pflegeumfang','Sind Erdarbeiten geplant?','Höhen, Aushub und Abfuhr'],
 ['Welches konkrete Ergebnis erwarten Sie?','Maße, Material, Schnittstellen und Leistungsgrenzen','Gibt es besondere Auflagen?','Nachweise, Fristen und Zuständigkeit']]
const safe27=s=>esc(String(s??''))
class Call27 extends HTMLElement{
 connectedCallback(){this.innerHTML='<details><summary>Fragen nach Gewerk · Antworten ins LV</summary><label>Gewerk<select>'+homeTradeInfo.map(([t],i)=>'<option value="'+i+'">'+esc(t)+'</option>').join('')+'</select></label><div></div></details>'
 const sel=this.querySelector('select'),box=this.querySelector('div')
 let initial=homeTradeInfo.findIndex(([t])=>gwCallCtx?.data.title?.toLowerCase().includes(t.toLowerCase()))
 if(initial>=0)sel.value=initial
 const show=()=>{let q=trades27[+sel.value];box.innerHTML=q.map((l,i)=>'<label '+(i===3?'hidden':'')+'>'+esc(l)+(i===2?'<select><option>Offen</option><option>Ja</option><option>Nein</option></select>':'<input maxlength="320">')+'</label>').join('')+'<button type="button">Antworten in interne LV-Notizen einfügen</button><p role="status"></p>'
 const choice=box.querySelector('select');choice.onchange=()=>box.querySelectorAll('label')[3].hidden=choice.value!=='Ja'
 box.querySelector('button').onclick=()=>{let dest=this.closest('form').elements.namedItem('internal_notes'),values=[...box.querySelectorAll('input,select')].map(e=>e.closest('label').hidden?'':e.value.trim()),msg=box.querySelector('p')
 const lines=values.map((v,i)=>v&&v!=='Offen'?q[i]+' – '+v:'').filter(Boolean)
 if(!lines.length){msg.textContent='Erst Antworten eintragen.';return}
 let text=homeTradeInfo[+sel.value][0]+'\n'+lines.join('\n'),out=[dest.value.trim(),text].filter(Boolean).join('\n')
 if(dest.value.includes(text)){msg.textContent='Bereits übernommen.';return}
 if(out.length>(dest.maxLength>0?dest.maxLength:1200)){msg.textContent='Zu lang für interne Notizen. Bitte Antworten kürzen.';return}
 dest.value=out;dest.dispatchEvent(new Event('input',{bubbles:true}));msg.textContent='In die Notizen übernommen. Vor dem Abschluss des Gesprächs prüfen.'}}
 sel.onchange=show;show()
 this.addEventListener('input',e=>e.stopPropagation());this.addEventListener('change',e=>e.stopPropagation())
 }}
customElements.define('gw-trade-questions',Call27)
let expiry27;const draftKey27='gw-project-draft-r27'
function clear27(){clearTimeout(expiry27);try{sessionStorage.removeItem(draftKey27)}catch{}}
function read27(){try{let d=JSON.parse(sessionStorage.getItem(draftKey27));if(d&&d.until>Date.now()&&d.kind===requestKind&&d.data&&typeof d.data==='object')return d;if(d?.until<Date.now())clear27()}catch{}}
customElements.define('gw-project-draft',class extends HTMLElement{
 connectedCallback(){
 if(token||gwPrivateAccess)return
 const f=this.closest('form'),saved=read27()
 if(!f)return
 this.innerHTML='<div class="w-draft"><label><input type="checkbox" '+(saved?'checked':'')+'> Projektentwurf für 2 Stunden in diesem Tab behalten</label><small>Nur Projektdaten. Keine Kontaktdaten oder Codes in den Freitext eingeben. Nach zwei Stunden ohne Änderung verfällt der Entwurf. Beim Versand oder Abwählen wird er entfernt.</small><p role="status"></p>'+(saved?'<button type="button" class="alt">Entwurf wiederherstellen</button>':'')+'</div>'
 const cb=this.querySelector('input'),msg=this.querySelector('p');if(saved){clearTimeout(expiry27);expiry27=setTimeout(clear27,Math.max(0,saved.until-Date.now()))}
 const save=()=>{if(!cb.checked){clear27();msg.textContent='';return}
 let raw={...projectDraft,...Object.fromEntries(new FormData(f))},data={}
 for(let k of ['trade','zip','title','customer_type','description','start','budget','urgency','deadline'])if(typeof raw[k]==='string')data[k]=raw[k]
 try{sessionStorage.setItem(draftKey27,JSON.stringify({kind:requestKind,until:Date.now()+7200000,data}));clearTimeout(expiry27);expiry27=setTimeout(clear27,7200000);msg.textContent='Entwurf im Tab gespeichert.'}catch{msg.textContent='Lokale Speicherung nicht verfügbar.'}}
 cb.onchange=()=>{if(!cb.checked)this.querySelector('button')?.remove();save()}
 f.addEventListener('input',e=>{if(!this.contains(e.target)&&cb.checked&&['trade','zip','title','customer_type','description','start','budget','urgency','deadline'].includes(e.target.name))save()})
 const b=this.querySelector('button');if(b)b.onclick=()=>{let d=read27();if(!d)return;projectDraft=d.data;projectStep=0;restoredRequest()}
 }})
function catalog27(a,items){
 let grid=a.querySelector('[data-results27]');if(!grid)return
 let bar=document.createElement('div');bar.className='w-bar';bar.innerHTML='<label>Aktuelle Trefferseite<select><option value="original">Standard</option><option value="deadline">Kürzeste Frist zuerst</option><option value="region">Nach Region</option></select></label><label>Quelle<select><option value="">Alle Quellen</option>'+[...new Set(items.map(j=>j.source).filter(Boolean))].map(s=>'<option>'+esc(s)+'</option>').join('')+'</select></label><label><input type="checkbox"> Frist in den nächsten 7 Tagen</label><label><input type="checkbox"> Ähnliche Titel und Orte bündeln</label><span aria-live="polite"></span>'
 grid.before(bar)
 bar.onchange=()=>{let [sort,src]=bar.querySelectorAll('select'),[urgent,merge]=bar.querySelectorAll('input'),list=items.filter(j=>(!src.value||j.source===src.value)&&(!urgent.checked||Date.parse(j.deadline)>=Date.now()&&Date.parse(j.deadline)<Date.now()+7*864e5))
 if(sort.value==='deadline')list.sort((x,y)=>Date.parse(x.deadline)-Date.parse(y.deadline))
 if(sort.value==='region')list.sort((x,y)=>String(x.region).localeCompare(y.region))
 const groups=new Map;list.forEach((j,i)=>{let key=merge.checked?[j.title,j.region].join('|').toLowerCase().replace(/\s+/g,' '):i;if(!groups.has(key))groups.set(key,[]);groups.get(key).push(j)})
 bar.querySelector('span').textContent=list.length+' Treffer auf dieser Seite'
 grid.innerHTML=[...groups.values()].map(g=>catalogCard(g[0],!!token)+(g.length>1?'<details><summary>'+ (g.length-1)+' ähnliche Bekanntmachungen</summary>'+g.slice(1).map(j=>catalogCard(j,!!token)).join('')+'</details>':'')).join('')||'<p>Keine passenden Treffer auf dieser Seite.</p>'}
}
const css27=document.createElement('style')
css27.textContent=`
gw-hub,gw-project-draft,gw-invites,gw-trade-questions{display:block;min-width:0;max-width:100%;margin:12px 0}
.w-panel,.w-draft,gw-hub details,gw-trade-questions details{padding:clamp(12px,2vw,22px);background:#fff;color:#173044;border:1px solid #d5e0e9;border-radius:14px;overflow-wrap:anywhere;margin:10px 0}
.w-panel summary,gw-trade-questions summary{font-weight:650;cursor:pointer}
.w-head,.w-row,.w-bar,.w-panel nav{display:flex;position:static;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:10px;padding:12px 0;background:transparent;color:inherit;height:auto;box-shadow:none}
.w-row{border-bottom:1px solid #e1eaef}.w-row>*{min-width:0;max-width:100%}.w-panel nav{justify-content:flex-start}
.w-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,210px),1fr));align-items:end;gap:12px;margin:12px 0}.w-grid .wide{grid-column:1/-1}
.w-tile,.w-panel button.w-tile{background:#edf4fc;color:#153652;display:grid;gap:6px;padding:16px;border:1px solid #cbdbec;border-radius:14px;text-align:left;width:100%;height:auto}.w-tile strong{font-size:23px}
.w-panel button.w-tile.picked,.w-panel button.w-tile:hover{background:#075e61;color:white}
.w-tag{background:#e5effe;color:#224e84;display:inline-block;font-size:13px;border-radius:7px;padding:5px 9px;margin:3px}.w-tag.green{background:#d7f3e7;color:#055938}.w-tag.red{background:#ffe5e1;color:#9e2926}.w-tag.amber{background:#fff1cc;color:#774000}
.w-panel button,gw-invites button{margin:3px;white-space:normal;height:auto}
.w-panel label,gw-trade-questions label:not([hidden]){display:block;margin:7px 0}
.w-panel input:not([type=checkbox]),.w-panel textarea,.w-panel select,gw-trade-questions select,gw-trade-questions input{width:100%;min-width:0;max-width:100%;background:#f8fbff;color:#153652;padding:10px;border:1px solid #bbcdda;border-radius:8px}
.w-panel input[type=checkbox],.w-bar input,.w-draft input,gw-invites input[type=checkbox],gw-team input[type=checkbox]{width:auto;min-height:0}
.w-panel [draggable]{cursor:move}.w-panel .erp-data-table{color:#183748}
:focus-visible{outline:3px solid #1977b6;outline-offset:3px}
@media(max-width:680px){.wizard-panel,gw-team article,gw-invites article,.w-panel{padding:12px!important;max-width:100%;min-width:0}.wizard-panel .row,.wizard-panel .actions,.w-bar,.w-row{flex-direction:column;align-items:stretch}.wizard-panel input,.wizard-panel textarea,.wizard-panel select,.w-bar select,gw-team input,gw-team select,.w-panel select{font-size:16px;max-width:100%;min-width:0}.wizard-panel button,gw-invites button,.w-panel button,gw-team button{min-height:44px;max-width:100%;overflow-wrap:anywhere}.w-grid,gw-invites .grid{grid-template-columns:minmax(0,1fr)}}
@media(prefers-reduced-motion:reduce){*{scroll-behavior:auto!important;transition:none!important;animation:none!important}}
`
document.head.append(css27)
function classify27(file){
 const s=file.name.toLowerCase()
 if(/angebot|offerte|quotation/.test(s))return 'offer'
 if(/zertifikat|nachweis|bescheinigung|qualifikation/.test(s))return 'qualification'
 if(/mail|anlage|anhang/.test(s))return 'email_attachment'
 return ''
}
document.addEventListener('change',async e=>{
 const el=e.target;if(!el.matches('form[data-form="gw_file_write"] input[name="upload"]'))return
 const f=el.form,file=el.files?.[0],hint=f.querySelector('[data-file27]')
 if(!hint||!file)return
 const category=classify27(file),code=file.name.match(/(?:AU|AN)-\d{4}-\d{6,}/i)?.[0]
 if(category&&f.elements.category.value==='other')f.elements.category.value=category
 hint.textContent=[category?'Vorschlag nach Dateiname · '+gwFileTypes[category]:'Dokumentart bitte wählen',code?'Referenz im Dateinamen · '+code:'',Math.ceil(file.size/1024)+' KB'].filter(Boolean).join(' · ')
 if(file.size<=2097152){
 let hash=await gwFileHash(new Uint8Array(await file.arrayBuffer()))
 if(el.files[0]!==file)return
 if(gwFileData?.rows?.some(r=>r.sha256===hash))hint.textContent+=' · Datei bereits in dieser Akte. Vorhandene Zuordnung prüfen.'
 }
})
function fileSummary27(rows){
 let size=rows.reduce((n,r)=>n+Number(r.size_bytes||0),0),unique=new Map(rows.map(r=>[r.sha256,r.size_bytes])),dup=size-[...unique.values()].reduce((s,n)=>s+Number(n||0),0)
 return '<p>Anhänge · '+(size/1048576).toFixed(2)+' von 20 MB · '+rows.length+' von 100 Dateien'+(dup>0?' · '+Math.ceil(dup/1024)+' KB mehrfach vorhanden':'')+'</p><progress max="20971520" value="'+size+'" aria-label="Speicher für Anhänge"></progress>'
}
function hints27(t){
 const refs=[...new Set(t.toUpperCase().match(/\b(?:AN|AU)-\d{4}-\d{6,}\b/g)||[])]
 return {refs,mail:t.match(/[\w.+-]+@[\w.-]+\.[a-z]{2,}/i)?.[0]||'',subject:t.match(/^(?:subject|betreff):\s*(.+)$/im)?.[1]?.trim().slice(0,160)||'',amount:t.match(/\d[\d.]*,\d{2}\s*(?:€|EUR)/i)?.[0]||'',deadline:t.match(/(?:fällig|frist|gültig bis)\s*:?\s*(\d{1,2}\.\d{1,2}\.\d{4})/i)?.[1]||''}
}
function checkIban27(raw){
 let s=String(raw).toUpperCase().replace(/\s/g,'')
 if(!/^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/.test(s)||s.startsWith('DE')&&!/^DE\d{20}$/.test(s))return false
 let n=0;for(let ch of s.slice(4)+s.slice(0,4)){let x=parseInt(ch,36);n=(n*(x>9?100:10)+x)%97}return n===1
}

