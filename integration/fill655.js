// Isolated local form pass. Exercise native constraints without changing the validators.
// Leave hidden IDs and the fixture's original options intact.
for(const field of f.elements){
 if(!field.willValidate||field.validity.valid)continue
 if(field.tagName==='SELECT'){
  const opt=[...field.options].find(o=>!o.disabled&&o.value)
  if(opt)field.value=opt.value
 }else if(['checkbox','radio'].includes(field.type)){
  field.checked=true
 }else if(field.type==='file'){
  const dt=new DataTransfer()
  dt.items.add(new File(['Fiktiver Beleg 655'], 'test655.txt',{type:'text/plain'}))
  field.files=dt.files
 }else if(field.type==='date')field.value=field.max||field.min||'2027-01-15'
 else if(field.type==='datetime-local')field.value=field.max||field.min||'2027-01-15T12:00'
 else if(field.type==='number')field.value=field.min||'1'
 else if(field.type==='email'||field.name==='address'&&f.elements.subject)field.value='test@example.invalid'
 else if(/price|amount|qty|score/i.test(field.name))field.value='1'
 else field.value='Fiktiver Vorgang 655'.slice(0,field.maxLength>0?field.maxLength:50)
}
