import express from 'express';
import { opciones, plantilla, completarRegion } from './plantilla.js';
import { iniciar, normal } from './vinculos.js';
import cors from 'cors';
import multer from 'multer';
import Database from 'better-sqlite3';
import XLSX from 'xlsx';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const app = express();
const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 10 * 1024 * 1024 } });
const db = new Database(process.env.DB_FILE || 'guardias.sqlite');
const previews = new Map();
function normalizeMatch(value) {
  return String(value ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').trim().toLowerCase().replace(/\s+/g, ' ');
}
function normalizeRut(value) {
  const raw = String(value ?? '').replace(/[^0-9kK]/g, '');
  if (raw.length < 2) return String(value ?? '').trim();
  return `${raw.slice(0, -1)}-${raw.slice(-1).toUpperCase()}`;
}
const GEOCODIFICACION_URL = process.env.GEOCODIFICACION_URL || 'https://script.google.com/macros/s/AKfycbw9lSGxhF_0WFRFfvQTi4CAEdSBOGioZhl3dGZpTZ25d473vUeNW6mCXdYbqKRNfpSkww/exec';
db.pragma('journal_mode = WAL');
db.exec(`CREATE TABLE IF NOT EXISTS guardias (id INTEGER PRIMARY KEY, rut TEXT UNIQUE, nombre_completo TEXT NOT NULL, telefono TEXT, direccion TEXT, comuna TEXT, region TEXT, jornada TEXT, cargo TEXT, estado TEXT NOT NULL DEFAULT 'Activo', latitud REAL, longitud REAL, codigo_instalacion TEXT, instalacion_asignada TEXT, actualizado_en TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS instalaciones (id INTEGER PRIMARY KEY, codigo_instalacion TEXT UNIQUE, nombre TEXT NOT NULL, direccion TEXT, comuna TEXT, region TEXT, cliente TEXT, tipo_instalacion TEXT, estado TEXT NOT NULL DEFAULT 'Activo', latitud REAL, longitud REAL, actualizado_en TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS auditoria (id INTEGER PRIMARY KEY, entidad TEXT NOT NULL, accion TEXT NOT NULL, cantidad INTEGER NOT NULL, creado_en TEXT NOT NULL);`);

function seedFromLocalData() {
  if (db.prepare('SELECT COUNT(*) AS total FROM guardias').get().total > 0 || db.prepare('SELECT COUNT(*) AS total FROM instalaciones').get().total > 0) return;
  try {
    const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
    const guardiasFile = path.join(root, 'Colaboradores_Ordenados.xlsx');
    const instalacionesFile = path.join(root, 'Instalaciones_Ordenados.xlsx');
    const guardiasRows = XLSX.utils.sheet_to_json(XLSX.read(fs.readFileSync(guardiasFile), { type: 'buffer' }).Sheets[XLSX.read(fs.readFileSync(guardiasFile), { type: 'buffer' }).SheetNames[0]], { defval: null });
    const instalacionesRows = XLSX.utils.sheet_to_json(XLSX.read(fs.readFileSync(instalacionesFile), { type: 'buffer' }).Sheets[XLSX.read(fs.readFileSync(instalacionesFile), { type: 'buffer' }).SheetNames[0]], { defval: null });
    const now = new Date().toISOString();
    const guardia = db.prepare('INSERT OR IGNORE INTO guardias (rut,nombre_completo,telefono,direccion,comuna,region,jornada,cargo,estado,latitud,longitud,codigo_instalacion,instalacion_asignada,actualizado_en) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)');
    const instalacion = db.prepare('INSERT OR IGNORE INTO instalaciones (codigo_instalacion,nombre,direccion,comuna,region,estado,latitud,longitud,actualizado_en) VALUES (?,?,?,?,?,?,?,?,?)');
    const value = (row, ...keys) => { for (const key of keys) if (row[key] !== null && row[key] !== undefined && row[key] !== '') return row[key]; return null; };
    const tx = db.transaction(() => {
      for (const g of guardiasRows) {
        const rut = value(g, 'RUT', 'Rut-Dv', 'Rut');
        const nombre = [value(g, 'Nombres'), value(g, 'Apellido paterno'), value(g, 'Apellido materno')].filter(Boolean).join(' ') || value(g, 'nombre_completo');
        guardia.run(rut, nombre, value(g, 'Celular', 'telefono'), value(g, 'Dirección domicilio', 'direccion'), value(g, 'Comuna domicilio', 'comuna'), value(g, 'Región domicilio', 'region'), value(g, 'Jornada', 'jornada'), 'GUARDIA', 'Activo', value(g, 'Latitud', 'lat'), value(g, 'Longitud', 'lng'), value(g, 'codigo_instalacion'), value(g, 'Instalación asignada', 'instalacion_asignada'), now);
      }
      for (const i of instalacionesRows) instalacion.run(value(i, 'codigo', 'codigo_instalacion'), value(i, 'instalacion', 'nombre'), value(i, 'direccion', 'direccion_original'), value(i, 'comuna', 'comuna_original'), value(i, 'region', 'zona'), 'Activo', value(i, 'Latitud', 'latitud'), value(i, 'Longitud', 'longitud'), now);
    });
    tx();
    console.log('Datos locales iniciales cargados en SQLite');
  } catch (error) { console.warn('No se pudo cargar la semilla local:', error.message); }
}
function seedComplete() {
  if (process.env.RESEED !== '1' && (db.prepare('SELECT COUNT(*) total FROM guardias').get().total || db.prepare('SELECT COUNT(*) total FROM instalaciones').get().total)) return;
  if (process.env.RESEED === '1') db.exec('DELETE FROM guardias; DELETE FROM instalaciones;');
  const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
  const files = fs.readdirSync(root).filter(f => f.toLowerCase().endsWith('.xlsx'));
  const read = f => { const b=XLSX.read(fs.readFileSync(path.join(root,f)),{type:'buffer'}); return XLSX.utils.sheet_to_json(b.Sheets[b.SheetNames[0]],{defval:null}); };
  const gs=files.filter(f=>/^colaboradores.*\.xlsx$/i.test(f)).flatMap(read), ins=files.filter(f=>/instalaciones.*\.xlsx$/i.test(f)).flatMap(read);
  const canon=s=>String(s||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-z0-9]/gi,'').toLowerCase();
  const val=(r,...ks)=>{const w=ks.map(canon),k=Object.keys(r).find(x=>w.includes(canon(x)));return k&&r[k]!==''?r[k]:null;}; const num=v=>v==null||v===''?null:Number(String(v).replace(',','.'))||null;
  const gm=new Map(), im=new Map();
  for(const r of gs){const rut=val(r,'RUT','Rut-Dv','Rut');if(!rut)continue;const x={rut:String(rut).trim(),nombre:[val(r,'Nombres'),val(r,'Apellido paterno'),val(r,'Apellido materno')].filter(Boolean).join(' ')||val(r,'nombre_completo'),telefono:val(r,'Celular','telefono'),direccion:val(r,'Direccion domicilio','direccion'),comuna:val(r,'Comuna domicilio','comuna'),region:val(r,'Region domicilio','region'),jornada:val(r,'Jornada','jornada'),latitud:num(val(r,'Latitud','lat','latitud')),longitud:num(val(r,'Longitud','lng','longitud')),codigo:val(r,'codigo_instalacion'),asignada:val(r,'Instalacion asignada','instalacion_asignada')};const o=gm.get(x.rut);if(!o||(x.latitud!=null&&o.latitud==null))gm.set(x.rut,x);}
  for(const r of ins){const codigo=val(r,'codigo','codigo_instalacion'),direccion=val(r,'direccion','direccion_original'),comuna=val(r,'comuna','comuna_original'),nombre=val(r,'instalacion','nombre')||direccion||'Instalación sin nombre';const key=String(codigo||nombre+'|'+direccion+'|'+comuna);const x={codigo,nombre,direccion,comuna,region:val(r,'region','zona'),latitud:num(val(r,'Latitud','latitud_confirmada','latitud','lat')),longitud:num(val(r,'Longitud','longitud_confirmada','longitud','lng'))};const o=im.get(key);if(!o||(x.latitud!=null&&o.latitud==null))im.set(key,x);}
  const now=new Date().toISOString(); const g=db.prepare('INSERT OR IGNORE INTO guardias (rut,nombre_completo,telefono,direccion,comuna,region,jornada,cargo,estado,latitud,longitud,codigo_instalacion,instalacion_asignada,actualizado_en) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)'); const i=db.prepare('INSERT OR IGNORE INTO instalaciones (codigo_instalacion,nombre,direccion,comuna,region,estado,latitud,longitud,actualizado_en) VALUES (?,?,?,?,?,?,?,?,?)');
  db.transaction(()=>{for(const x of gm.values())g.run(x.rut,x.nombre,x.telefono,x.direccion,x.comuna,x.region,x.jornada,'GUARDIA','Activo',x.latitud,x.longitud,x.codigo,x.asignada,now);for(const x of im.values())i.run(x.codigo,x.nombre,x.direccion,x.comuna,x.region,'Activo',x.latitud,x.longitud,now);})(); console.log(`Catálogo completo: ${gm.size} guardias únicos, ${im.size} instalaciones únicas`);
}
db.pragma('foreign_keys = ON');
seedComplete();
const links = iniciar(db);
// Excel puede entregar teléfonos enteros como texto decimal.
function limpiarTelefono(value) {
  if (value == null) return null;
  return String(value).trim().replace(/^(\+?\d{9}|\+?56\d{9})[.,]0+$/, '$1');
}
const corregirTelefono = db.prepare('UPDATE guardias SET telefono=? WHERE id=? AND telefono=?');
db.transaction(() => {
  for (const {id, telefono} of db.prepare("SELECT id, telefono FROM guardias WHERE telefono LIKE '%.0%' OR telefono LIKE '%,0%'").all()) {
    const limpio = limpiarTelefono(telefono);
    if (limpio !== telefono) corregirTelefono.run(limpio, id, telefono);
  }
})();

app.use(cors()); app.use(express.json());
app.get('/health', (_, res) => res.json({ ok: true }));
app.get('/api/guardias', (req, res) => list('guardias', req, res));
app.get('/api/instalaciones', (req, res) => list('instalaciones', req, res));
app.get('/api/plantillas/:entidad', async (req, res, next) => {
  const columns = req.params.entidad === 'guardias'
    ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','codigo_instalacion','instalacion_asignada']
    : req.params.entidad === 'instalaciones'
      ? ['codigo_instalacion','nombre','direccion','comuna','region','cliente']
      : null;
  if (!columns) return res.status(404).json({ error: 'Plantilla no disponible' });
  let file;
  try {
    file = await plantilla(columns,opciones(links.catalogo()));
  } catch(error){return next(error);}
  res.setHeader('Cache-Control','no-store');
  res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  res.setHeader('Content-Disposition', `attachment; filename=plantilla_${req.params.entidad}.xlsx`);
  res.send(file);
});
app.patch('/api/guardias/:id', (req, res) => update('guardias', req.params.id, req.body, res));
app.patch('/api/instalaciones/:id', (req, res) => update('instalaciones', req.params.id, req.body, res));
app.delete('/api/guardias/:id', (req, res) => deactivate('guardias', req.params.id, res));
app.delete('/api/instalaciones/:id', (req, res) => deactivate('instalaciones', req.params.id, res));
app.delete('/api/guardias/:id/permanente', (req, res) => removePermanently('guardias', req.params.id, res));
app.delete('/api/instalaciones/:id/permanente', (req, res) => removePermanently('instalaciones', req.params.id, res));

app.post('/api/importaciones/:entidad/preview', upload.single('archivo'), (req, res) => {
  const table = req.params.entidad === 'guardias' ? 'guardias' : req.params.entidad === 'instalaciones' ? 'instalaciones' : null;
  if (!table || !req.file) return res.status(400).json({ error: 'Entidad o archivo inválido' });
  const workbook = XLSX.read(req.file.buffer, { type: 'buffer' });
  const rows = XLSX.utils.sheet_to_json(workbook.Sheets[workbook.SheetNames[0]], { defval: null })
    .filter(row=>Object.values(row).some(v=>String(v??'').trim()));
  const key = table === 'guardias' ? 'rut' : 'codigo_instalacion';
  const existing = new Set(db.prepare(`SELECT ${key} FROM ${table} WHERE ${key} IS NOT NULL`).all().map(r => String(r[key]).trim()));
  const seen = new Set(); const result = { total: rows.length, nuevos: 0, actualizados: 0, duplicados: 0, errores: 0, filas: [] };
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna'] : ['codigo_instalacion','nombre','direccion','comuna'];
  rows.forEach((row, index) => {
    completarRegion(row);
    if (table === 'guardias' && row.rut != null) row.rut = normalizeRut(row.rut);
    const missing = required.filter(c => row[c] == null || String(row[c]).trim() === '');
    const value = row[key] == null ? '' : String(row[key]).trim();
    let estado = missing.length ? 'error' : existing.has(value) ? 'actualizado' : 'nuevo';
    if (value && seen.has(value)) estado = 'duplicado';
    if (value) seen.add(value);
    result[estado === 'error' ? 'errores' : estado === 'duplicado' ? 'duplicados' : estado === 'nuevo' ? 'nuevos' : 'actualizados']++;
    result.filas.push({
      fila: row.__rowNum__ + 1,
      identificador: value,
      nombre: table === 'guardias' ? row.nombre_completo : row.nombre,
      instalacion: table === 'guardias' ? (row.instalacion_asignada || row.codigo_instalacion) : row.nombre,
      estado,
      errores: missing,
    });
  });
  const token = crypto.randomUUID();
  if(table==='guardias'){
    const cat=links.catalogo(), choices=opciones(cat);
    const current=db.prepare('SELECT instalacion_id FROM guardias WHERE rut=?');
    const groups=new Map();
    rows.forEach((row,index)=>{
      const info=result.filas[index];
      const name=normal(row.instalacion_asignada), code=normal(row.codigo_instalacion);
      const previous=!name&&!code ? current.get(row.rut??null)?.instalacion_id : null;
      const site=previous ? choices.resolve({instalacion_asignada:choices.labels.find(l=>choices.selected(l).id===previous)}) : choices.resolve(row);
      if(site){
        info.destino=site.id;
        info.instalacion=site.nombre;
      } else if(info.estado!=='duplicado'){
        const group=name||code ? JSON.stringify([name,code]) : String(index);
        if(!groups.has(group)) groups.set(group,index);
        info.grupo=String(groups.get(group));
      }
    });
    if(groups.size) result.opciones=choices.labels;
  }
  previews.set(token, { table, rows, result, createdAt: Date.now() });
  res.json({ token, entidad: table, ...result });
});

app.post('/api/importaciones/confirmar/:token', async (req, res) => {
  const preview = previews.get(req.params.token);
  if (!preview) return res.status(404).json({ error: 'Vista previa expirada o inexistente' });
  if (Date.now() - preview.createdAt > 15 * 60 * 1000) {
    previews.delete(req.params.token);
    return res.status(410).json({ error: 'La vista previa expiró' });
  }
  const table = preview.table;
  if(!preview.rows.length || preview.result.errores) return res.status(400).json({error:'Revisa el archivo'});
  const choices=opciones(links.catalogo());
  const bind=db.prepare('UPDATE guardias SET instalacion_id=? WHERE rut=?');
  const columns = table === 'guardias' ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','cargo','estado','latitud','longitud','codigo_instalacion','instalacion_asignada'] : ['codigo_instalacion','nombre','direccion','comuna','region','cliente','tipo_instalacion','estado','latitud','longitud'];
  const key = table === 'guardias' ? 'rut' : 'codigo_instalacion';
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna'] : ['codigo_instalacion','nombre','direccion','comuna'];
  let nuevos = 0; let actualizados = 0; let errores = 0;
  const now = new Date().toISOString();
  const stmt = db.prepare(`INSERT INTO ${table} (${columns.join(',')}, actualizado_en) VALUES (${columns.map(() => '?').join(',')}, ?) ON CONFLICT(${key}) DO UPDATE SET ${columns.filter(c => c !== key).map(c => `${c}=excluded.${c}`).join(',')}, actualizado_en=excluded.actualizado_en`);
  const afectados = new Set();
  const buscar = db.prepare(`SELECT id,direccion,comuna,region,latitud,longitud FROM ${table} WHERE ${key}=?`);
  const mismaDireccion = (a,b) => {
    const anterior={...a};
    completarRegion(anterior);
    return ['direccion','comuna','region'].every(k=>normal(anterior[k])===normal(b[k]));
  };
  const tx = db.transaction(() => preview.rows.forEach((row,index) => {
    if(preview.result.filas[index].estado==='duplicado') return;
    if (required.some(c => row[c] == null || String(row[c]).trim() === '')) { errores++; return; }
    if (table === 'guardias') row.rut = normalizeRut(row.rut);
    if (table === 'guardias') row.telefono = limpiarTelefono(row.telefono);
    row.estado = 'Activo';
    let site;
    if (table === 'guardias') {
      const info=preview.result.filas[index];
      site=info.grupo!=null ? choices.selected(req.body?.selecciones?.[info.grupo]) : choices.resolve(row);
      if(info.destino && !normal(row.instalacion_asignada) && !normal(row.codigo_instalacion)){
        const actual=db.prepare('SELECT instalacion_id FROM guardias WHERE rut=?').get(row.rut);
        site=choices.selected(choices.labels.find(l=>choices.selected(l).id===actual?.instalacion_id));
      }
      if(!site || (info.destino && info.destino!==site.id)) throw Error('Instalación inválida');
      row={...row,cargo:'GUARDIA',codigo_instalacion:site.codigo_instalacion,instalacion_asignada:site.nombre};
    }
    row[key] = String(row[key]).trim();
    if (afectados.has(row[key])) return;
    const exists = buscar.get(row[key]);
    const conservar = exists && mismaDireccion(exists,row);
    row.latitud = conservar ? exists.latitud : null;
    row.longitud = conservar ? exists.longitud : null;
    stmt.run(...columns.map(c => row[c] ?? null), now);
    if(site) bind.run(site.id,row.rut);
    afectados.add(row[key]);
    exists ? actualizados++ : nuevos++;
  }));
  try {
    db.transaction(()=>{
      tx();
      links.refresh();
    })();
  } catch {return res.status(409).json({error:'No se guardó la importación. Revisa las vinculaciones.'});}
  previews.delete(req.params.token);
  const pendientes = [...afectados].map(k=>buscar.get(k)).filter(p=>p.latitud==null || p.longitud==null);
  let geocodificacion = { enviados: 0, correctas: 0, pendientes: pendientes.length };
  if (pendientes.length && GEOCODIFICACION_URL) {
    try {
      const groups = new Map();
      for (const p of pendientes) {
        const key = JSON.stringify([p.direccion,p.comuna,p.region].map(normalizeMatch));
        if (!groups.has(key)) groups.set(key, []);
        groups.get(key).push(p);
      }
      const byId = new Map([...groups.values()].map(group=>[`${table}-${group[0].id}`,group]));
      const direcciones = [...byId].map(([id,[p]])=>({id,direccion:p.direccion,comuna:p.comuna,region:p.region}));
      const response = await fetch(GEOCODIFICACION_URL, { method:'POST', headers:{'Content-Type':'application/json'}, body: JSON.stringify({direcciones}), signal:AbortSignal.timeout(90000) });
      const payload = await response.json();
      const save = db.prepare(`UPDATE ${table} SET latitud=?, longitud=? WHERE id=? AND direccion=? AND comuna=? AND region IS ? AND actualizado_en=?`);
      for (const item of payload.resultados || []) {
        if (!['ok','duplicada'].includes(item.estado) || !byId.has(item.id)) continue;
        const lat = Number(item.latitud), lng = Number(item.longitud);
        if (!(lat < 0 && lat >= -90 && lng < 0 && lng >= -180)) continue;
        for (const p of byId.get(item.id)) {
          geocodificacion.correctas += save.run(lat,lng,p.id,p.direccion,p.comuna,p.region,now).changes;
        }
        byId.delete(item.id);
      }
      geocodificacion.enviados = direcciones.length;
    } catch (error) {
      geocodificacion.mensaje = 'Geocodificación pendiente: ' + error.message;
    }
  }
  db.prepare('INSERT INTO auditoria (entidad, accion, cantidad, creado_en) VALUES (?,?,?,?)').run(table, 'confirmar_importacion', nuevos + actualizados, now);
  geocodificacion.pendientes = pendientes.length - geocodificacion.correctas;
  res.json({ ok: true, entidad: table, nuevos, actualizados, errores, geocodificacion });
});

app.post('/api/importaciones/:entidad', upload.single('archivo'), (req, res) => {
  const entidad = req.params.entidad;
  const table = entidad === 'guardias' ? 'guardias' : entidad === 'instalaciones' ? 'instalaciones' : null;
  if (!table || !req.file) return res.status(400).json({ error: 'Entidad o archivo inválido' });
  const rows = XLSX.utils.sheet_to_json(XLSX.read(req.file.buffer, { type: 'buffer' }).Sheets[XLSX.read(req.file.buffer, { type: 'buffer' }).SheetNames[0]], { defval: null });
  const now = new Date().toISOString(); const errors = []; let imported = 0;
  if (table === 'guardias') {
    for (const row of rows) row.telefono = limpiarTelefono(row.telefono);
  }
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna','jornada','estado'] : ['codigo_instalacion','nombre','direccion','comuna','estado'];
  const columns = table === 'guardias' ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','cargo','estado','latitud','longitud','codigo_instalacion','instalacion_asignada'] : ['codigo_instalacion','nombre','direccion','comuna','region','cliente','tipo_instalacion','estado','latitud','longitud'];
  const insert = db.prepare(`INSERT INTO ${table} (${columns.join(',')}, actualizado_en) VALUES (${columns.map(() => '?').join(',')}, ?) ON CONFLICT(${table === 'guardias' ? 'rut' : 'codigo_instalacion'}) DO UPDATE SET ${columns.filter(c => c !== (table === 'guardias' ? 'rut' : 'codigo_instalacion')).map(c => `${c}=excluded.${c}`).join(',')}, actualizado_en=excluded.actualizado_en`);
  const tx = db.transaction(() => rows.forEach((row, i) => { const missing = required.filter(c => row[c] == null || String(row[c]).trim() === ''); if (missing.length) return errors.push({ fila: i + 2, campos: missing }); insert.run(...columns.map(c => row[c]), now); imported++; }));
  tx(); db.prepare('INSERT INTO auditoria (entidad, accion, cantidad, creado_en) VALUES (?,?,?,?)').run(table, 'importar', imported, now);
  res.json({ entidad: table, filas: rows.length, importados: imported, errores: errors });
});

function update(table,id,body,res) {
  const fields=db.pragma(`table_info(${table})`).map(c=>c.name);
  const allowed=Object.keys(body).filter(k=>fields.includes(k)&&!['id','instalacion_id','actualizado_en'].includes(k));
  if(!allowed.length) return res.status(400).json({error:'Sin campos válidos'});
  db.transaction(()=>{
    db.prepare(`UPDATE ${table} SET ${allowed.map(k=>k+'=?').join(',')}, actualizado_en=? WHERE id=?`)
      .run(...allowed.map(k=>body[k]),new Date().toISOString(),id);
    links.refresh();
  })();
  res.json({ok:true});
}
function list(table, req, res) {
  const cat=links.catalogo();
  const estado=String(req.query.estado || 'Activo');
  const q=normal(req.query.q);
  const rows=db.prepare(`SELECT * FROM ${table} ORDER BY actualizado_en DESC`).all()
    .filter(r=>estado==='todos'||r.estado===estado)
    .map(r=>{
      const site=table==='guardias'?cat.asignada(r):cat.byId.get(r.id);
      if(table==='guardias') r.instalacion_id=site?.id??null;
      if(!site) return r;
      r.clave_sucursal = ['','s/n','sn','sin codigo','-'].includes(normal(site.codigo_instalacion))
        ? 'nombre:'+normal(site.nombre) : 'codigo:'+normal(site.codigo_instalacion);
      r.alias=[...site.alias,r.instalacion_asignada].filter(Boolean).join(' ');
      if(table==='guardias'){
        r.instalacion_asignada=site.nombre;
        r.codigo_instalacion=site.codigo_instalacion;
      }
      return r;
    }).filter(r=>!q||[r.nombre_completo,r.nombre,r.rut,r.instalacion_asignada,r.codigo_instalacion,r.alias,r.comuna,r.direccion].some(v=>normal(v).includes(q)));
  res.json({total:rows.length,resultados:rows});
}
function deactivate(table, id, res) { const result = db.prepare(`UPDATE ${table} SET estado='Inactivo', actualizado_en=? WHERE id=?`).run(new Date().toISOString(), id); if (!result.changes) return res.status(404).json({ error: 'Registro no encontrado' }); res.json({ ok: true, estado: 'Inactivo' }); }
function removePermanently(table, id, res) { const result = db.prepare(`DELETE FROM ${table} WHERE id=?`).run(id); if (!result.changes) return res.status(404).json({ error: 'Registro no encontrado' }); res.json({ ok: true, eliminado: true }); }
app.listen(process.env.PORT || 8787, () => console.log(`API disponible en http://localhost:${process.env.PORT || 8787}`));
