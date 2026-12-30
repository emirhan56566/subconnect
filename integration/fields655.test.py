"""Clipboard double, local certificate form and non-writing permission checks."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('intake530',"print('R530 OK:")
try:
 ev("""()=>{window.copies655=[];Object.defineProperty(navigator,'clipboard',{value:{writeText:async t=>copies655.push(t)}})}""")
 q('[data-action=guest_copy]').click()
 p.wait_for_function('()=>copies655.length===1&&!busy')
 assert ev("()=>!!copies655[0]&&copies655[0]===requestReceipt.trackingCode")
 ev("""()=>{requestReceipt={text:'Prüfvorschau 655'};view='receipt';showReceipt()}""")
 q('[data-action=copy_request]').click()
 p.wait_for_function('()=>copies655.length===2&&!busy')
 assert ev("()=>copies655[1]==='Prüfvorschau 655'")
 geo=q('a[href="https://www.geonames.org/"]').first
 assert geo.evaluate("a=>a.target==='_blank'&&a.relList.contains('noopener')&&a.relList.contains('noreferrer')")
 assert not errors,errors
 print('PASS tracking code and preview copied to local double, attribution link attributes')
finally:
 b.close();pw.stop()

fixture('network580',"field('job').select_option(job)")
try:
 other=loc('.list580 [data-do580=firm][aria-pressed=false]').first
 partner=other.get_attribute('data-val')
 other.click()
 assert loc('.list580 [data-do580=firm][aria-pressed=true]').get_attribute('data-val')==partner
 ev("""()=>{window.certs655=[];const fn=window.fetch
 window.fetch=(url,options)=>{
 if(!url.endsWith('gw_erp_partner_master_write'))return fn(url,options)
 certs655.push(JSON.parse(options.body))
 return Promise.resolve(new Response(JSON.stringify({recorded:true,external_action:false})))
 }}""")
 loc('summary').filter(has_text='Zertifikate').click()
 form=loc('[data-edit580=certificate]')
 form.locator('button').click()
 assert form.locator('[name=name]').evaluate('x=>x.validity.valueMissing')
 form.locator('[name=name]').fill('Testzertifikat')
 form.locator('[name=evidence]').fill('ab')
 form.locator('button').click()
 assert form.locator('[name=evidence]').evaluate('x=>x.validity.tooShort')
 assert ev("()=>!certs655.length")
 form.locator('[name=evidence]').fill('Musterunterlage')
 form.locator('[name=expires_on]').fill('2030-01-01')
 form.locator('button').click()
 ready()
 assert ev("""id=>certs655.length===1&&certs655[0].p_master===id&&certs655[0].p_action==='certificate'
 &&certs655[0].p_data.evidence==='Musterunterlage'&&certs655[0].p_data.expires_on==='2030-01-01'""",partner)
 assert not errors,errors
 field('job').select_option(job)
 assert loc('button.pin580.job').first.is_disabled()
 click('switch')
 person=loc('[data-do580=person][aria-pressed=false]').first
 uid=person.get_attribute('data-val',timeout=4000)
 person.click()
 assert loc('[data-do580=person][aria-pressed=true]').get_attribute('data-val')==uid
 assert not errors,errors
 print('PASS disabled map marker and switch to another employee')
 print('PASS second contractor, empty name, short evidence, certificate assignment')
finally:
 db.terminate();db.wait()
 b.close();pw.stop()
