import datetime as dt, io, importlib.util, pathlib, zipfile
p=pathlib.Path(__file__).with_name("gw-v3-bkms-adapter.py")
spec=importlib.util.spec_from_file_location("bkms",p)
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
now=dt.datetime(2026,12,12,tzinfo=dt.timezone.utc)
xml=b'''<ContractNotice xmlns="urn:test" xmlns:cbc="urn:cbc" xmlns:cac="urn:cac"><cbc:ID>123456</cbc:ID><cac:ProcurementProject><cbc:Name>Fiktiver Auftrag</cbc:Name><cac:MainCommodityClassification><cbc:ItemClassificationCode>45000000</cbc:ItemClassificationCode></cac:MainCommodityClassification></cac:ProcurementProject><cac:TenderSubmissionDeadlinePeriod><cbc:EndDate>2027-01-20</cbc:EndDate></cac:TenderSubmissionDeadlinePeriod></ContractNotice>'''
a=m.normalize_xml(xml,now)
assert a["external_id"]=="123456" and a["sector"]=="construction" and a["cpv_codes"]==["45000000"]
assert m.normalize_xml(xml.replace(b"2027-01-20",b"2020-01-20"),now) is None
assert m.normalize_xml(xml.replace(b"ContractNotice",b"ContractAwardNotice"),now) is None
assert m.normalize_xml(b"<!DOCTYPE x [<!ENTITY x SYSTEM 'file:///etc/passwd'>]>"+xml,now) is None
assert m.normalize_xml(xml.replace(b"<cbc:EndDate>2027-01-20</cbc:EndDate>",b""),now) is None
buf=io.BytesIO()
with zipfile.ZipFile(buf,"w") as z:
    z.writestr("a.xml",xml);z.writestr("b.xml",xml)
assert len(m.normalize_zip(buf.getvalue(),now))==1
print("6 BKMS adapter fixture checks passed")
