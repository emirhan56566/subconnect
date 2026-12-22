export function qa55(source,revision){
 const setup=`
 const token='qa',berlinDate=()=>'2026-12-21',esc=x=>String(x??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;')
 const homeTradeInfo=[['Malerarbeiten','Anstrich, Malerarbeiten']],trades27=[['Farbton?']]
 let data,published,quote
 const rpc29=async(n,{p_op,p_data})=>{
 if(p_op==='overview')return structuredClone(data)
 if(p_op==='publish'){published=p_data;data.lots=[{...p_data,id:'t',bids:[{state:'Offen',name:'Beispiel'}]}];return {}}
 if(p_op==='portal')return {request:true,enabled:true,company:'Beispiel',items:[{...published,id:'t',state:quote?'Angebot':'Offen',total:quote?12345:null,prices:quote?.prices}]}
 if(p_op==='bid'){quote=p_data;return {}}
 throw Error(p_op)}
 `
 async function test(){
 const out=document.querySelector('output'),root=document.querySelector('main'),wait=()=>new Promise(r=>setTimeout(r,45))
 const el=q=>{const x=root.querySelector(q);if(!x)throw Error(q+' '+root.querySelector('[role=status]')?.textContent);return x}
 const click=async q=>{el(q).click();await wait()},check=(ok,n)=>{if(!ok)throw Error(n);out.textContent+='\n✓ '+n}
 try{
 const xml='<GAEB xmlns="http://www.gaeb.de/GAEB_DA_XML/DA83/3.3"><Award><DP>83</DP><BoQ><BoQBody><Itemlist><Item><Qty>1.5</Qty><QU>m2</QU><Description><OutlineText>Testanstrich</OutlineText></Description></Item></Itemlist></BoQBody></BoQ></Award></GAEB>'
 check(parseQA(xml)[0].unit==='m²','X83 · Menge und Einheit')
 let rejected=false;try{parseQA('<!DOCTYPE GAEB>'+xml)}catch{rejected=true}
 check(rejected,'XML mit DTD gesperrt')
 for(const w of [390,1180]){
 data={jobs:[{id:'j',title:'Musterobjekt',region:'Neuwied',text:'Fassade 100 m²'}],partners:[{partner:'p',name:'Beispiel',trade:'Malerarbeiten',region:'Neuwied',verified:true,account:true,slots:1,valid:'2099-01-01'}],requests:[],masters:[],lots:[]}
 published=quote=null;root.style.width=w+'px';root.innerHTML='<gw-tenders55></gw-tenders55>';await wait()
 for(const page of ['partners','prices','compare','draft']){
 await click('[data-act=page][data-id='+page+']')
 check(root.scrollWidth<=w,w+' px · '+page)}
 const form=el('[data-op=publish]'),f=form.elements
 f.job.value='j';f.job.dispatchEvent(new Event('change',{bubbles:true}))
 f.trade.value='Malerarbeiten';f.trade.dispatchEvent(new Event('input',{bubbles:true}))
 await click('[data-act=needs]');check(el('[data-questions]').textContent.includes('100 m²'),w+' px · Mengenhinweis')
 await click('[data-act=availability]');out.textContent+='\n'+el('[data-questions]').textContent
 el('[name=name]').value='Anstrich';el('[name=qty]').value='1';el('[name=partners]').checked=true
 await click('[data-act=previewLot]');f.confirmed.checked=true;form.requestSubmit();await wait()
 check(published?.partners[0]==='p'&&!!el('[data-act=xls]'),w+' px · Bietervorschau und Freigabe')
 root.innerHTML='<gw-bidder55></gw-bidder55>';await wait()
 const bid=el('[data-op=bid]');bid.elements.p0.value='123,45';bid.elements.p0.dispatchEvent(new Event('input',{bubbles:true}));bid.elements.confirmed.checked=true
 check(el('[data-total]').textContent.includes('123,45'),w+' px · Angebotssumme')
 bid.requestSubmit();await wait()
 check(quote?.prices[0]===12345&&root.textContent.includes('Testangebot abgegeben'),w+' px · Angebotsabgabe')
 }
 out.textContent+='\nAlle Prüfungen erfolgreich.'
 }catch(err){out.textContent+='\nFehler · '+err.message}
 root.remove()
 }
 return {html:'<!doctype html><html lang="de"><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'self\'; style-src \'unsafe-inline\'; form-action \'none\'"><title>Gewerkora · Ausschreibungstest</title><style>*{box-sizing:border-box}body{font:16px/1.6 system-ui;color:#113c43;margin:4vw}output{white-space:pre-line}main{position:absolute;left:-6000px}</style><h2>R55 · Lokale Testdaten</h2><output>'+revision+'</output><main inert></main><script src="tender-test-'+revision+'.js"></script></html>',js:setup+source.replace("document.head.append(style55)","document.head.append(style55);globalThis.parseQA=gaeb55")+'\n;('+test.toString()+')()'}
}
