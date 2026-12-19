'use strict';
// Default Supabase Auth invite/recovery link: verified access token in URL fragment only.
(() => {
 const cfg=window.GW_V2_CONFIG||{}, endpoint='https://oyyvkppkqtermfzqbbeb.supabase.co';
 const params=new URLSearchParams(location.hash.slice(1));
 let access=['invite','recovery'].includes(params.get('type'))&&(params.get('access_token')||'').length<=12000&&/^[A-Za-z0-9_.-]+$/.test(params.get('access_token')||'')?params.get('access_token'):'';
 history.replaceState(null,'',location.pathname); // no token in history, logs, storage or outgoing URL
 const status=document.getElementById('status'),form=document.getElementById('password-form'),button=document.getElementById('submit');
 const show=(message,error=false)=>{status.textContent=message;status.className=error?'error':'';};
 const clear=()=>{access='';form.reset();form.hidden=true;};
 const valid=cfg.hosted===true&&cfg.url?.replace(/\/$/,'')===endpoint&&/^sb_publishable_[A-Za-z0-9_-]+$/.test(cfg.publishableKey||'');
 async function auth(path,method,body){return fetch(endpoint+'/auth/v1/'+path,{method,headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+access,'Content-Type':'application/json'},...(body?{body:JSON.stringify(body)}:{}),cache:'no-store',redirect:'error',signal:AbortSignal.timeout(12000)});}
 if(!valid||!access){clear();show('Der Link fehlt, ist abgelaufen oder ungültig. Bitte fordere beim Administrator einen neuen Link an.',true);return;}
 (async()=>{try{const r=await auth('user','GET');if(!r.ok)throw Error();const u=await r.json();if(!u?.id||!u.email_confirmed_at||u.is_anonymous)throw Error();show('Wähle jetzt ein neues Passwort für dein Benutzerkonto.');form.hidden=false;}catch{clear();show('Der Link konnte nicht bestätigt werden. Bitte fordere einen neuen Link an.',true);}})();
 form.addEventListener('submit',async e=>{e.preventDefault();if(!access||button.disabled)return;const password=form.elements.password.value,repeat=form.elements.confirm.value;if(password!==repeat){show('Die beiden Passwörter stimmen nicht überein.',true);return;}if(password.length<12||password.length>128){show('Bitte verwende 12 bis 128 Zeichen.',true);return;}button.disabled=true;
 try{const r=await auth('user','PUT',{password});if(!r.ok){if(r.status===401||r.status===403){clear();show('Der Link ist nicht mehr gültig. Bitte fordere einen neuen an.',true);}else show('Das Passwort wurde nicht gespeichert. Bitte prüfe die Passwortanforderungen.',true);return;}
  await auth('logout?scope=global','POST').catch(()=>{});clear();show('Dein Passwort wurde gespeichert. Du kannst dich jetzt mit dem neuen Passwort anmelden.');
 }catch{show('Speicherung nicht bestätigt. Bitte versuche dich anzumelden oder fordere einen neuen Link an.',true);clear();}finally{button.disabled=false;}
 });
})();
