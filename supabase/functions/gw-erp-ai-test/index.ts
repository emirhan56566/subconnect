// Deliberately fixed fictional fixtures. No free prompts, real data, DB retrieval, tools or external action.
const project="https://oyyvkppkqtermfzqbbeb.supabase.co";
const origins=new Set(["https://gewerkora-staging.onrender.com","https://gewerkora.com","https://www.gewerkora.com"]);
const tasks={
 needs:"Fiktive Anfrage: Badrenovierung, 8 m², gewünschter Beginn in 6 Wochen, Budget 9000 EUR, Boden und Dusche. Erstelle eine Bedarfscheckliste und offene Rückfragen.",
 matching:"Fiktiver Fall: Elektroprüfung. A: passende Qualifikation, Verfügbarkeit unbekannt. B: verfügbar, Qualifikation unbestätigt. C: unpassendes Gewerk. Erkläre Eignung und Sperrkriterien, keine Freigabe.",
 offers:"Fiktive Angebote A 1200 EUR inklusive Material, B 950 EUR ohne Material, C 1150 EUR mit unklarer Leistung. Vergleiche transparent; zeige fehlende Angaben, keine Auswahl.",
 email:"Fiktiver Betrieb und Kunde, fehlendes Startdatum. Formuliere einen höflichen internen E-Mail-Entwurf mit Platzhaltern, ohne zu senden.",
 document:"Fiktiver Dokumententext: Versicherung bis 30.06.2027, Tätigkeitsbereich Elektro, keine Aussage zum Deckungsumfang. Extrahiere Angaben und offene Prüfungen, bestätige nichts als echt.",
 report:"Fiktive Kennzahlen: 12 Anfragen, 3 beidseitig bestätigt, 2 Testrechnungen, 1000 EUR Testzahlungen, 600 EUR Testausgaben. Erläutere Kennzahlen und Grenzen, keine steuerliche GuV.",
 risk:"Fiktiver Vorgang: Versicherung abgelaufen, Kunde wartet, Angebot nicht bestätigt. Nenne interne Risiken und sichere menschliche Prüfschritte.",
 workflow:"Fiktiver neuer Vermittlungsvorgang. Erstelle eine interne Aufgabenliste mit Reihenfolge, Prüfungen und persönlicher Rechnungsfreigabe. Keine autonome Aktion."
};
const env=k=>Deno.env.get(k)||"";
function pubKey(){try{const k=JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS")).default;if(typeof k==="string"&&k.startsWith("sb_publishable_"))return k;}catch{}return env("SUPABASE_ANON_KEY");}
function reply(status,data,origin){return new Response(JSON.stringify(data),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...(origin?{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}:{})}});}
async function rpc(name,body,token){const k=pubKey();if(!k)throw Error("CONFIG");const r=await fetch(project+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:k,Authorization:token,"Content-Type":"application/json"},body:JSON.stringify(body),redirect:"error",signal:AbortSignal.timeout(10000)});if(!r.ok)throw Error("AUTH");return r.json();}
Deno.serve(async(req)=>{
 const origin=req.headers.get("origin")||"";
 if(!origins.has(origin))return reply(403,{error:"ORIGIN"},"");
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}});
 if(req.method!=="POST"||env("SUPABASE_URL").replace(/\/$/,"")!==project)return reply(403,{error:"FORBIDDEN"},origin);
 const token=req.headers.get("authorization")||"";
 if(token.length>12000||!/^Bearer [A-Za-z0-9_.-]+$/.test(token))return reply(401,{error:"AUTH_REQUIRED"},origin);
 try{
 const raw=await req.text();if(raw.length>1024)return reply(413,{error:"SIZE"},origin);
 const d=JSON.parse(raw);
 const state=await rpc("gw_owner_security_status",{},token);
 if(state?.aal2!==true)return reply(403,{error:"AUTHENTICATOR_REQUIRED"},origin);
 const api=env("OPENAI_API_KEY"),model=env("GW_AI_MODEL");
 const configured=env("GW_AI_TEST_ENABLED")==="true"&&!!api&&/^[a-zA-Z0-9._:-]{1,120}$/.test(model);
 if(d.action==="status")return reply(200,{test_only:true,configured,free_questions:false,company_data:false},origin);
 if(d.action!=="run"||d.explicit_test!==true||typeof d.task!=="string"||!Object.hasOwn(tasks,d.task)||Object.keys(d).some(k=>!["action","task","explicit_test"].includes(k)))return reply(400,{error:"FIXED_TASK_REQUIRED"},origin);
 if(!configured)return reply(503,{error:"MODEL_NOT_CONFIGURED"},origin);
 const id=await rpc("gw_erp_ai_test_claim",{p_task:d.task},token);
 if(typeof id!=="string"||! /^[0-9a-f-]{36}$/i.test(id))return reply(403,{error:"QUOTA"},origin);
 const res=await fetch("https://api.openai.com/v1/responses",{method:"POST",headers:{Authorization:"Bearer "+api,"Content-Type":"application/json"},body:JSON.stringify({model,instructions:"Du bearbeitest ausschliesslich einen fiktiven Gewerkora-Test. Antworte kurz auf Deutsch. Keine echten Namen, keine Freigaben, keine Zahlungen, kein Versand, keine unbelegten Behauptungen. Kennzeichne fehlende Informationen. Gib ausschliesslich einen menschlich zu pruefenden Entwurf aus.",input:tasks[d.task],max_output_tokens:700,store:false}),redirect:"error",signal:AbortSignal.timeout(45000)});
 if(!res.ok)return reply(502,{error:"PROVIDER_NOT_CONFIRMED"},origin);
 const x=await res.json();
 const out=(Array.isArray(x.output)?x.output:[]).filter(y=>y?.type==="message").flatMap(y=>Array.isArray(y.content)?y.content:[]).filter(y=>y?.type==="output_text"&&typeof y.text==="string").map(y=>y.text).join("\n").slice(0,12000);
 if(!out)return reply(502,{error:"NO_OUTPUT"},origin);
 return reply(200,{test_only:true,company_data:false,external_action:false,task:d.task,result:out},origin);
 }catch{return reply(403,{error:"NOT_COMPLETED"},origin);}
});
