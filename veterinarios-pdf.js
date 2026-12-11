// Ficha profesional imprimible, sin datos personales privados. PDF A4 autónomo sin CDN.
const W=1240,H=1754;
const enc=new TextEncoder();
const utf=s=>enc.encode(s);
const join=parts=>{const n=parts.reduce((a,b)=>a+b.length,0),out=new Uint8Array(n);let at=0;for(const p of parts){out.set(p,at);at+=p.length;}return out;};
export function pdfDeJpegs(images){
 if(!images.length)throw Error('Sin páginas');
 const chunks=[utf('%PDF-1.4\n%MIMOS\n')],offsets=[0];let pos=chunks[0].length;
 function obj(id,...parts){const x=join([utf(id+' 0 obj\n'),...parts,utf('\nendobj\n')]);offsets[id]=pos;chunks.push(x);pos+=x.length;}
 obj(1,utf('<< /Type /Catalog /Pages 2 0 R >>'));
 obj(2,utf('<< /Type /Pages /Count '+images.length+' /Kids ['+images.map((_,i)=>(3+i*3)+' 0 R').join(' ')+'] >>'));
 images.forEach((image,i)=>{
  const p=3+i*3,c=p+1,im=p+2,stream=utf('q 595.28 0 0 841.89 0 0 cm /Im0 Do Q');
  obj(p,utf('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595.28 841.89] /Resources << /XObject << /Im0 '+im+' 0 R >> >> /Contents '+c+' 0 R >>'));
  obj(c,utf('<< /Length '+stream.length+' >>\nstream\n'),stream,utf('\nendstream'));
  obj(im,utf('<< /Type /XObject /Subtype /Image /Width '+W+' /Height '+H+' /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length '+image.length+' >>\nstream\n'),image,utf('\nendstream'));
 });
 const xref=pos;chunks.push(utf('xref\n0 '+offsets.length+'\n0000000000 65535 f \n'+offsets.slice(1).map(x=>String(x).padStart(10,'0')+' 00000 n \n').join('')+'trailer\n<< /Size '+offsets.length+' /Root 1 0 R >>\nstartxref\n'+xref+'\n%%EOF\n'));
 return new Blob(chunks,{type:'application/pdf'});
}
function lineas(ctx,value,max){
 const words=String(value||'—').split(/\s+/),out=[];let line='';
 for(const w of words){let token=w;while(ctx.measureText(token).width>max){let i=1;while(i<token.length&&ctx.measureText(token.slice(0,i+1)).width<=max)i++;if(line){out.push(line);line='';}out.push(token.slice(0,i));token=token.slice(i);}
  if(line&&ctx.measureText(line+' '+token).width>max){out.push(line);line=token;}else line+=(line?' ':'')+token;
 }
 if(line)out.push(line);return out;
}
export async function crearFichaPDF(d){
 const p=d.profesional||{},personal=d.personal||{},pages=[];let canvas,ctx,y;
 // La misma imagen del banner, teñida mediante su canal alfa para conservar el isologo.
 const estilos=getComputedStyle(document.documentElement),fondoLogo=estilos.getPropertyValue('--mimo-primary').trim()||'#a94b26',colorLogo=estilos.getPropertyValue('--mimo-on-primary').trim()||'#fff8ed';
 const logo=new Image();logo.src=new URL('./Imágenes/identidad/mimos-icon-512.png',import.meta.url).href;await logo.decode();
 const sello=document.createElement('canvas');sello.width=logo.naturalWidth;sello.height=logo.naturalHeight;const tinta=sello.getContext('2d');tinta.drawImage(logo,0,0);tinta.globalCompositeOperation='source-in';tinta.fillStyle=colorLogo;tinta.fillRect(0,0,sello.width,sello.height);
 const fecha=new Date().toLocaleDateString('es-AR'),estado=d.estado==='aprobado'&&d.verificado_en?'Matrícula comprobada administrativamente · '+new Date(d.verificado_en).toLocaleDateString('es-AR'):'Matrícula declarada · Estado: '+(d.estado||'borrador');
 function pagina(){
  canvas=document.createElement('canvas');canvas.width=W;canvas.height=H;ctx=canvas.getContext('2d');
  ctx.fillStyle='#fffaf3';ctx.fillRect(0,0,W,H);ctx.fillStyle=fondoLogo;ctx.fillRect(0,0,W,215);
  ctx.drawImage(sello,90,125-240*sello.height/sello.width,240,240*sello.height/sello.width);
  ctx.fillStyle=colorLogo;
  ctx.font='26px system-ui,sans-serif';ctx.fillText('FICHA PROFESIONAL VETERINARIA',93,175);
  ctx.fillStyle='#ffffff';ctx.fillRect(70,260,1100,1320);ctx.strokeStyle='#e2cfc0';ctx.lineWidth=3;ctx.strokeRect(70,260,1100,1320);
  ctx.fillStyle='#54382c';ctx.font='24px system-ui,sans-serif';ctx.fillText('Generada: '+fecha,90,1640);ctx.fillText('Ficha informativa de Mimos. No acredita habilitación profesional.',90,1680);
  ctx.fillText('Página '+(pages.length+1),90,1715);y=320;
 }
 function cerrar(){const b=atob(canvas.toDataURL('image/jpeg',.94).split(',')[1]);pages.push(Uint8Array.from(b,x=>x.charCodeAt(0)));}
 function campo(label,value){
  ctx.font='bold 25px system-ui,sans-serif';if(y>1470){cerrar();pagina();}
  ctx.fillStyle='#a94b26';ctx.fillText(label.toUpperCase(),112,y);y+=42;
  ctx.font='30px system-ui,sans-serif';const ls=lineas(ctx,value,1015);for(const l of ls){if(y>1510){cerrar();pagina();ctx.font='30px system-ui,sans-serif';}ctx.fillStyle='#30251f';ctx.fillText(l,112,y);y+=41;}y+=28;
 }
 pagina();
 // Solo la foto expresamente incorporada al perfil profesional, nunca la foto privada.
 if(/^data:image\/jpeg;base64,[A-Za-z0-9+/]+=*$/.test(p.foto||'')){try{const img=new Image();img.src=p.foto;await img.decode();const s=Math.min(img.width,img.height);ctx.drawImage(img,(img.width-s)/2,(img.height-s)/2,s,s,112,y-8,180,180);y+=210;}catch{}}
 campo('Nombre y apellido', [personal.nombre,personal.apellido].filter(Boolean).join(' '));
 campo('Nombre profesional visible',p.nombre);campo('Matrícula',p.matricula);campo('Jurisdicción y entidad emisora',[p.jurisdiccion,p.entidad].filter(Boolean).join(' · '));
 campo('Estado de verificación',estado);campo('Localidad y provincia',[p.localidad,p.provincia,p.pais].filter(Boolean).join(' · '));campo('Especialidades',p.especialidades);campo('Servicios',p.servicios);campo('Especies',p.especies);campo('Contacto profesional autorizado',[p.telefono,p.whatsapp?'WhatsApp '+p.whatsapp:''].filter(Boolean).join(' · '));
 cerrar();return pdfDeJpegs(pages);
}
export async function descargarFicha(d){
 const blob=await crearFichaPDF(d),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='Mimos-ficha-veterinaria.pdf';document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),60000);
}
