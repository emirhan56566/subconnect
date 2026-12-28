"""Read-only pilot for the German BKMS Open Data export (CC0).
No DB writes, no customer contact fields, no extraction to disk.
Only positive contract-notice types with a known future deadline are normalized.
Production activation requires version/change/withdrawal and cross-source reconciliation.
"""
import argparse, datetime as dt, io, json, re, urllib.parse, urllib.request, zipfile
import xml.etree.ElementTree as ET
MAX_ARCHIVE=32*1024*1024
MAX_EXPANDED=128*1024*1024
MAX_XML=2*1024*1024
BASE="https://oeffentlichevergabe.de/api/notice-exports"
UTC=dt.timezone.utc
ID=re.compile(r"^(?:[0-9]{1,15}|[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12})$")
def local(tag): return tag.rsplit("}",1)[-1]
def children(e,tag): return [x for x in e if local(x.tag)==tag]
def texts(e,tag): return [(x.text or "").strip() for x in e.iter() if local(x.tag)==tag and (x.text or "").strip()]
def first(e,tag): return next(iter(texts(e,tag)),"")
def sector(codes):
    sectors={dict(zip(("45","71","60","63","72","48","90","77","79","50"),("construction","construction","transport","transport","it","it","cleaning","garden","services","industry"))).get(x[:2],"other") for x in codes}
    return next(iter(sectors)) if len(sectors)==1 else "other"
def parse_deadline(s):
    # Date only: conservative midnight in Germany. Never invent deadline time.
    from zoneinfo import ZoneInfo
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}(?:Z|[+-]\d{2}:\d{2})?",s): return None
    try:
        if len(s)==10: return dt.datetime.fromisoformat(s).replace(tzinfo=ZoneInfo("Europe/Berlin")).astimezone(UTC)
        return dt.datetime.fromisoformat(s[:10]+"T00:00:00"+s[10:].replace("Z","+00:00")).astimezone(UTC)
    except ValueError: return None
def normalize_xml(data,now=None):
    if len(data)>MAX_XML or re.search(br"<!\s*(DOCTYPE|ENTITY)",data,re.I) or b"\0" in data: return None
    try: root=ET.fromstring(data)
    except ET.ParseError: return None
    if local(root.tag)!="ContractNotice": return None
    # Change notices are not yet safe to merge; hold until lifecycle rules exist.
    if any(local(x.tag) in ("Changes","ChangeNotice","NoticeChange") for x in root.iter()): return None
    id_=next((x.text.strip() for x in children(root,"ID") if x.text and ID.fullmatch(x.text.strip())),"")
    if not id_:return None
    projects=children(root,"ProcurementProject")
    title=first(projects[0],"Name") if projects else ""
    if not title:return None
    dates=[]
    for p in root.iter():
        if local(p.tag) in ("TenderSubmissionDeadlinePeriod","ParticipationRequestReceptionPeriod"):
            dates.extend(parse_deadline(x) for x in texts(p,"EndDate"))
    dates=[d for d in dates if d is not None]
    if not dates or min(dates)<=(now or dt.datetime.now(UTC)):return None
    codes=sorted({m.group(1) for p in root.iter() if local(p.tag)=="ItemClassificationCode" for m in [re.fullmatch(r"(\d{8})(?:-\d)?",(p.text or "").strip())] if m})[:100]
    return {"external_id":id_,"title":title[:120],"sector":sector(codes),"region":"Deutschland","deadline":min(dates).isoformat(),"cpv_codes":codes,"source":"BKMS","source_url":"https://oeffentlichevergabe.de/ui/de/search/details?"+id_}
def normalize_zip(data,now=None):
    if len(data)>MAX_ARCHIVE:raise ValueError("archive limit")
    result={}
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        entries=z.infolist()
        if len(entries)>10000 or sum(x.file_size for x in entries)>MAX_EXPANDED:raise ValueError("expanded archive limit")
        for info in entries:
            if info.is_dir() or not info.filename.lower().endswith(".xml") or info.file_size>MAX_XML:continue
            if info.flag_bits&1:continue
            item=normalize_xml(z.read(info),now)
            if item:result[item["external_id"]]=item
    return list(result.values())
def fetch(day):
    dt.date.fromisoformat(day)
    url=BASE+"?"+urllib.parse.urlencode({"pubDay":day,"format":"eforms.zip"})
    req=urllib.request.Request(url,headers={"User-Agent":"Gewerkora-Staging/1.0 (read-only Open Data pilot)"})
    with urllib.request.urlopen(req,timeout=40) as r:
        if urllib.parse.urlsplit(r.geturl()).hostname!="oeffentlichevergabe.de":raise ValueError("unexpected source host")
        data=r.read(MAX_ARCHIVE+1)
    return normalize_zip(data)
if __name__=="__main__":
    ap=argparse.ArgumentParser()
    ap.add_argument("--day",required=True)
    args=ap.parse_args()
    items=fetch(args.day)
    print(json.dumps({"source":"BKMS","normalized":len(items),"sample":items[:2],"mode":"read_only"},ensure_ascii=False))
