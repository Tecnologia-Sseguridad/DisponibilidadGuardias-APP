import ExcelJS from 'exceljs';
import { readFileSync } from 'node:fs';
import { normal } from './vinculos.js';

const regiones = JSON.parse(readFileSync(new URL('./comunas.json',import.meta.url),'utf8'));
const pares = regiones.flatMap(r=>r.comunas.map(c=>[c,r.region]))
  .sort(([a],[b])=>a.localeCompare(b,'es'));
const porComuna = new Map(pares.map(p=>[normal(p[0]),p]));
export function completarRegion(row){
  const par=porComuna.get(normal(row.comuna));
  if(par) [row.comuna,row.region]=par;
}

function buscador(book, listas) {
  const sheet=book.addWorksheet('Buscador',{views:[{state:'frozen',ySplit:4}]});
  sheet.getCell('A1').value='Buscar en el catálogo';
  sheet.getCell('A1').font={bold:true,size:15};
  sheet.getCell('A2').value='Escribe aquí →';
  sheet.mergeCells('B2:C2');
  sheet.getCell('B2').fill={type:'pattern',pattern:'solid',fgColor:{argb:'FFFFE49B'}};
  sheet.mergeCells('A3:D3');
  sheet.getCell('A3').value='Pulsa Enter y copia el resultado en la primera hoja con Pegado especial → Valores. Borra la búsqueda para ver todo.';
  sheet.getRow(2).height=26;
  listas.forEach(([title,range,size,width],i)=>{
    const col=String.fromCharCode(65+i), aux=String.fromCharCode(75+i);
    sheet.getColumn(col).width=width;
    sheet.getColumn(aux).hidden=true;
    sheet.getCell(col+'4').value=title;
    for(let j=1;j<=size;j++){
      const cell=sheet.getCell(aux+(j+4));
      cell.value={formula:`IF(OR($B$2="",ISNUMBER(SEARCH($B$2,INDEX(${range},${j})))),COUNT(${aux}$4:${aux}${j+3})+1,"")`};
      sheet.getCell(col+(j+4)).value={formula:`IFERROR(INDEX(${range},MATCH(${j},${aux}$5:${aux}$${size+4},0)),"")`};
    }
  });
  sheet.getRow(4).font={bold:true,color:{argb:'FFFFFFFF'}};
  sheet.getRow(4).fill={type:'pattern',pattern:'solid',fgColor:{argb:'FF554586'}};
}

const codigo = value => ['','s/n','sn','sin codigo','-','no disponible'].includes(normal(value))
  ? '' : normal(value);

export function opciones(cat) {
  const sites = cat.sites.filter(i=>i.estado==='Activo' && Number.isFinite(i.latitud) &&
    Number.isFinite(i.longitud) && Math.abs(i.latitud)<=90 && Math.abs(i.longitud)<=180 &&
    (i.latitud!==0 || i.longitud!==0));
  const labels = new Map(sites.map(i=>[
    [i.nombre,i.comuna,i.codigo_instalacion,i.direccion,'#'+i.id].filter(Boolean).join(' · '),i
  ]).sort(([a],[b])=>a.localeCompare(b,'es')));
  const codes = [...labels].filter(([,i])=>codigo(i.codigo_instalacion))
    .map(([label,i])=>[String(i.codigo_instalacion).trim(),label])
    .sort(([a],[b])=>a.localeCompare(b,'es',{numeric:true}));
  return {
    codes,
    labels:[...labels.keys()],
    resolve(row) {
      const name=String(row.instalacion_asignada??'').trim();
      const selected=labels.get(name);
      const code=codigo(row.codigo_instalacion);
      if(selected) return !code || code===codigo(selected.codigo_instalacion) ? selected : undefined;
      const site=cat.resolve({instalacion_asignada:name,codigo_instalacion:code});
      if(!site || !sites.includes(site)) return;
      if(name && ![site.nombre,...site.alias].some(n=>normal(n)===normal(name))) return;
      return site;
    },
    selected:label=>labels.get(label)
  };
}

export async function plantilla(columns,{labels,codes}) {
  const book=new ExcelJS.Workbook();
  book.calcProperties.fullCalcOnLoad=true;
  const guards=columns.includes('rut');
  const sheet=book.addWorksheet(guards?'guardias':'instalaciones',{views:[{state:'frozen',ySplit:1}]});
  const widths=guards?[18,35,20,38,25,50,15,24,80]:[24,36,40,25,50,30];
  sheet.columns=columns.map((header,i)=>({header,width:widths[i],style:{numFmt:['region','instalacion_asignada'].includes(header)?'General':'@'}}));
  const header=sheet.getRow(1);
  header.height=26;
  header.font={bold:true,color:{argb:'FFFFFFFF'}};
  header.fill={type:'pattern',pattern:'solid',fgColor:{argb:'FF554586'}};
  const catalog=book.addWorksheet('Catalogo',{state:'hidden'});
  catalog.addRows(labels.map((label,i)=>[label,...(codes[i]??[])]));
  const comuna=guards?'E':'D',region=guards?'F':'E';
  pares.forEach(([c,r],i)=>{
    catalog.getCell('D'+(i+1)).value=c;
    catalog.getCell('E'+(i+1)).value=r;
  });
  regiones.forEach((r,i)=>catalog.getCell('F'+(i+1)).value=r.region);
  const listas=[['Comuna','Comunas',pares.length,26],['Región','Regiones',regiones.length,50]];
  for(const [col,ref,name,n] of [[comuna,'D','Comunas',pares.length],[region,'F','Regiones',regiones.length]]){
    book.definedNames.add(`Catalogo!$${ref}$1:$${ref}$${n}`,name);
    sheet.dataValidations.add(col+'2:'+col+'1048576',{type:'list',formulae:[name],allowBlank:true,
      showInputMessage:true,prompt:'Para filtrar, usa la pestaña Buscador (B2). La comuna determina la región.',
      showErrorMessage:true,errorTitle:'Valor inválido',error:'Selecciona una opción del catálogo.'});
  }
  for(let row=2;row<=5001;row++){
    sheet.getCell(region+row).value={formula:`IF(${comuna}${row}="","",IFERROR(VLOOKUP(${comuna}${row},Catalogo!$D$1:$E$${pares.length},2,FALSE),""))`};
  }
  if(guards && codes.length){
    listas.push(['Código','Codigos',codes.length,20]);
    book.definedNames.add('Catalogo!$B$1:$B$'+codes.length,'Codigos');
    sheet.dataValidations.add('H2:H1048576',{type:'list',formulae:['Codigos'],allowBlank:true,
      showInputMessage:true,prompt:'Elige un código o deja esta celda vacía y elige el nombre en I.',
      showErrorMessage:true,errorTitle:'Código inválido',error:'Selecciona un código del catálogo.'});
    for(let row=2;row<=5001;row++){
      sheet.getCell('I'+row).value={formula:`IF(H${row}="","",IFERROR(VLOOKUP(H${row}&"",Catalogo!$B$1:$C$${codes.length},2,FALSE),""))`};
    }
  }
  if(guards && labels.length){
    listas.push(['Instalación','Sucursales',labels.length,80]);
    book.definedNames.add('Catalogo!$A$1:$A$'+labels.length,'Sucursales');
    sheet.dataValidations.add('I2:I1048576',{type:'list',formulae:['Sucursales'],allowBlank:true,
      showInputMessage:true,prompt:'Si elegiste un código, el nombre se completa solo. Para elegir por nombre, deja H vacía.',
      showErrorMessage:true,errorTitle:'Instalación inválida',error:'Selecciona una instalación de la lista.'});
  }
  buscador(book,listas);
  return book.xlsx.writeBuffer();
}
