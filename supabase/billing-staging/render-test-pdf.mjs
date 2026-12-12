// Synthetic preview only; not PDF/A, not a legal invoice.
export function renderTestPdf(d){
 if(!/^GW-TEST-\d{4}-\d{6}$/.test(d.document_number)||!["invoice","cancellation","replacement"].includes(d.kind))throw Error("Test-only document");
 const money=n=>{if(!Number.isSafeInteger(n))throw Error("Invalid cents");const a=Math.abs(n);return (n<0?"-":"")+Math.floor(a/100).toLocaleString("de-DE")+","+String(a%100).padStart(2,"0")+" EUR";};
 const esc=s=>String(s).replace(/[\\()]/g,"\\$&").replace(/[^\x20-\x7e]/g,"?");
 const cmd=[];const rect=(x,y,w,h,c)=>cmd.push(`${c} rg ${x} ${y} ${w} ${h} re f`);
 const tx=(x,y,s,size=11,b=false,color="0.08 0.14 0.20")=>cmd.push(`BT /${b?"F2":"F1"} ${size} Tf ${color} rg 1 0 0 1 ${x} ${y} Tm (${esc(s)}) Tj ET`);
 const title={invoice:"Musterrechnung",cancellation:"Stornorechnung",replacement:"Korrigierte Musterrechnung"}[d.kind];
 rect(0,716,595,126,"0.08 0.14 0.20");tx(42,785,"GEWERKORA",30,true,"1 1 1");tx(42,760,"Persoenliche Fachbetriebsvermittlung",12,false,"1 1 1");tx(42,740,"Bau | Handwerk | Gewerbe",10,false,"0.82 0.86 0.89");
 rect(42,676,511,28,"0.94 0.90 0.81");tx(54,685,"TESTBELEG - KEINE GUELTIGE RECHNUNG",11,true);
 tx(42,642,title,24,true);tx(42,615,d.document_number,13,true);tx(365,642,"Belegdatum: "+d.issue_date,10);tx(365,625,"Leistungsdatum: "+d.service_date,10);
 tx(42,578,"Rechnungssteller (fiktiv)",10,true);tx(306,578,"Rechnungsempfaenger (fiktiv)",10,true);
 for(const [x,a] of [[42,d.issuer_snapshot],[306,d.recipient_snapshot]]){tx(x,559,a.name);tx(x,543,a.street);tx(x,527,a.postal_code+" "+a.city);tx(x,511,"Deutschland");}
 if(d.original_number)tx(42,480,"Bezug: "+d.original_number,11,true);
 if(d.cancellation_number)tx(42,463,"Stornobeleg: "+d.cancellation_number,10);
 rect(42,421,511,28,"0.08 0.14 0.20");tx(54,431,"Leistung",11,true,"1 1 1");tx(405,431,"Betrag",11,true,"1 1 1");
 tx(54,397,"Vermittlungsleistung (Muster)",12);tx(405,397,money(d.net_cents),11);
 rect(42,375,511,1,"0.82 0.86 0.89");
 tx(306,351,"Nettobetrag");tx(405,351,money(d.net_cents));
 tx(306,330,"USt. 19 %");tx(405,330,money(d.vat_cents));
 rect(42,279,511,36,"0.91 0.94 0.96");tx(54,292,"Gesamtbetrag inkl. USt.",13,true);tx(405,292,money(d.gross_cents),13,true);
 tx(42,244,"Kein Zahlungsanspruch. Keine Zahlung ausloesen.",11,true);
 tx(42,223,"Nur zur internen technischen Pruefung.",10);
 rect(42,105,511,1,"0.82 0.86 0.89");tx(42,82,"GEWERKORA | Rechnungswesen",12,true);tx(42,65,"rechnung@gewerkora.com | gewerkora.com",10);tx(42,48,"Muster mit ausschliesslich fiktiven Rechnungsdaten.",9);
 const stream=cmd.join("\n")+"\n", objs=["<< /Type /Catalog /Pages 2 0 R >>","<< /Type /Pages /Kids [3 0 R] /Count 1 >>","<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R /F2 5 0 R >> >> /Contents 6 0 R >>","<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>","<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>",`<< /Length ${stream.length} >>\nstream\n${stream}endstream`];
 let pdf="%PDF-1.4\n",offs=[0];for(let i=0;i<objs.length;i++){offs.push(pdf.length);pdf+=`${i+1} 0 obj\n${objs[i]}\nendobj\n`;}
 const xref=pdf.length;pdf+="xref\n0 "+offs.length+"\n0000000000 65535 f \n"+offs.slice(1).map(x=>String(x).padStart(10,"0")+" 00000 n \n").join("")+`trailer\n<< /Size ${offs.length} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
 return pdf;
}
