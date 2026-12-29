import express from 'express';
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
seedComplete();

app.use(cors()); app.use(express.json());
app.get('/health', (_, res) => res.json({ ok: true }));
app.get('/api/guardias', (req, res) => list('guardias', req, res));
app.get('/api/instalaciones', (req, res) => list('instalaciones', req, res));
app.get('/api/plantillas/:entidad', (req, res) => {
  const columns = req.params.entidad === 'guardias'
    ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','codigo_instalacion','instalacion_asignada']
    : req.params.entidad === 'instalaciones'
      ? ['codigo_instalacion','nombre','direccion','comuna','region','cliente']
      : null;
  if (!columns) return res.status(404).json({ error: 'Plantilla no disponible' });
  const book = XLSX.utils.book_new();
  XLSX.utils.book_append_sheet(book, XLSX.utils.aoa_to_sheet([columns]), req.params.entidad);
  const file = XLSX.write(book, { type: 'buffer', bookType: 'xlsx' });
  res.setHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  res.setHeader('Content-Disposition', `attachment; filename=plantilla_${req.params.entidad}.xlsx`);
  res.send(file);
});
app.patch('/api/guardias/:id', (req, res) => update('guardias', req.params.id, req.body, res));
app.patch('/api/instalaciones/:id', (req, res) => update('instalaciones', req.params.id, req.body, res));
app.delete('/api/guardias/:id', (req, res) => deactivate('guardias', req.params.id, res));
app.delete('/api/instalaciones/:id', (req, res) => deactivate('instalaciones', req.params.id, res));

app.post('/api/importaciones/:entidad/preview', upload.single('archivo'), (req, res) => {
  const table = req.params.entidad === 'guardias' ? 'guardias' : req.params.entidad === 'instalaciones' ? 'instalaciones' : null;
  if (!table || !req.file) return res.status(400).json({ error: 'Entidad o archivo inválido' });
  const workbook = XLSX.read(req.file.buffer, { type: 'buffer' });
  const rows = XLSX.utils.sheet_to_json(workbook.Sheets[workbook.SheetNames[0]], { defval: null });
  const key = table === 'guardias' ? 'rut' : 'codigo_instalacion';
  const existing = new Set(db.prepare(`SELECT ${key} FROM ${table} WHERE ${key} IS NOT NULL`).all().map(r => String(r[key]).trim()));
  const seen = new Set(); const result = { total: rows.length, nuevos: 0, actualizados: 0, duplicados: 0, errores: 0, filas: [] };
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna'] : ['codigo_instalacion','nombre','direccion','comuna'];
  rows.forEach((row, index) => {
    const missing = required.filter(c => row[c] == null || String(row[c]).trim() === '');
    const value = row[key] == null ? '' : String(row[key]).trim();
    let estado = missing.length ? 'error' : existing.has(value) ? 'actualizado' : 'nuevo';
    if (value && seen.has(value)) estado = 'duplicado';
    if (value) seen.add(value);
    result[estado === 'error' ? 'errores' : estado === 'duplicado' ? 'duplicados' : estado === 'nuevo' ? 'nuevos' : 'actualizados']++;
    result.filas.push({ fila: index + 2, identificador: value, estado, errores: missing });
  });
  const token = crypto.randomUUID();
  previews.set(token, { table, rows, createdAt: Date.now() });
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
  const columns = table === 'guardias' ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','cargo','estado','latitud','longitud','codigo_instalacion','instalacion_asignada'] : ['codigo_instalacion','nombre','direccion','comuna','region','cliente','tipo_instalacion','estado','latitud','longitud'];
  const key = table === 'guardias' ? 'rut' : 'codigo_instalacion';
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna'] : ['codigo_instalacion','nombre','direccion','comuna'];
  let nuevos = 0; let actualizados = 0; let errores = 0;
  const now = new Date().toISOString();
  const stmt = db.prepare(`INSERT INTO ${table} (${columns.join(',')}, actualizado_en) VALUES (${columns.map(() => '?').join(',')}, ?) ON CONFLICT(${key}) DO UPDATE SET ${columns.filter(c => c !== key).map(c => `${c}=excluded.${c}`).join(',')}, actualizado_en=excluded.actualizado_en`);
  const tx = db.transaction(() => preview.rows.forEach(row => {
    if (required.some(c => row[c] == null || String(row[c]).trim() === '')) { errores++; return; }
    row.estado = 'Activo';
    if (table === 'guardias') row.cargo = 'GUARDIA';
    const exists = db.prepare(`SELECT id FROM ${table} WHERE ${key}=?`).get(String(row[key]).trim());
    stmt.run(...columns.map(c => row[c]), now);
    exists ? actualizados++ : nuevos++;
  }));
  tx();
  const pendientes = db.prepare(`SELECT id, direccion, comuna, region FROM ${table} WHERE (latitud IS NULL OR longitud IS NULL) AND estado='Activo'`).all();
  let geocodificacion = { enviados: 0, correctas: 0, pendientes: pendientes.length };
  if (pendientes.length && GEOCODIFICACION_URL) {
    try {
      const response = await fetch(GEOCODIFICACION_URL, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ direcciones: pendientes.map(p => ({ id: `${table}-${p.id}`, direccion: p.direccion, comuna: p.comuna, region: p.region })) }) });
      const payload = await response.json();
      for (const item of payload.resultados || []) {
        if (item.estado === 'ok') {
          const id = Number(String(item.id).split('-').pop());
          db.prepare(`UPDATE ${table} SET latitud=?, longitud=?, actualizado_en=? WHERE id=?`).run(item.latitud, item.longitud, now, id);
          geocodificacion.correctas++;
        }
      }
      geocodificacion.enviados = (payload.resultados || []).length;
    } catch (error) {
      geocodificacion.mensaje = 'Geocodificación pendiente: ' + error.message;
    }
  }
  db.prepare('INSERT INTO auditoria (entidad, accion, cantidad, creado_en) VALUES (?,?,?,?)').run(table, 'confirmar_importacion', nuevos + actualizados, now);
  previews.delete(req.params.token);
  res.json({ ok: true, entidad: table, nuevos, actualizados, errores, geocodificacion });
});

app.post('/api/importaciones/:entidad', upload.single('archivo'), (req, res) => {
  const entidad = req.params.entidad;
  const table = entidad === 'guardias' ? 'guardias' : entidad === 'instalaciones' ? 'instalaciones' : null;
  if (!table || !req.file) return res.status(400).json({ error: 'Entidad o archivo inválido' });
  const rows = XLSX.utils.sheet_to_json(XLSX.read(req.file.buffer, { type: 'buffer' }).Sheets[XLSX.read(req.file.buffer, { type: 'buffer' }).SheetNames[0]], { defval: null });
  const now = new Date().toISOString(); const errors = []; let imported = 0;
  const required = table === 'guardias' ? ['rut','nombre_completo','direccion','comuna','jornada','estado'] : ['codigo_instalacion','nombre','direccion','comuna','estado'];
  const columns = table === 'guardias' ? ['rut','nombre_completo','telefono','direccion','comuna','region','jornada','cargo','estado','latitud','longitud','codigo_instalacion','instalacion_asignada'] : ['codigo_instalacion','nombre','direccion','comuna','region','cliente','tipo_instalacion','estado','latitud','longitud'];
  const insert = db.prepare(`INSERT INTO ${table} (${columns.join(',')}, actualizado_en) VALUES (${columns.map(() => '?').join(',')}, ?) ON CONFLICT(${table === 'guardias' ? 'rut' : 'codigo_instalacion'}) DO UPDATE SET ${columns.filter(c => c !== (table === 'guardias' ? 'rut' : 'codigo_instalacion')).map(c => `${c}=excluded.${c}`).join(',')}, actualizado_en=excluded.actualizado_en`);
  const tx = db.transaction(() => rows.forEach((row, i) => { const missing = required.filter(c => row[c] == null || String(row[c]).trim() === ''); if (missing.length) return errors.push({ fila: i + 2, campos: missing }); insert.run(...columns.map(c => row[c]), now); imported++; }));
  tx(); db.prepare('INSERT INTO auditoria (entidad, accion, cantidad, creado_en) VALUES (?,?,?,?)').run(table, 'importar', imported, now);
  res.json({ entidad: table, filas: rows.length, importados: imported, errores: errors });
});

function update(table, id, body, res) { const allowed = Object.keys(body).filter(k => /^[a-z_]+$/.test(k)); if (!allowed.length) return res.status(400).json({ error: 'Sin campos válidos' }); const stmt = db.prepare(`UPDATE ${table} SET ${allowed.map(k => `${k}=@${k}`).join(',')}, actualizado_en=@now WHERE id=@id`); stmt.run({ ...body, now: new Date().toISOString(), id }); res.json({ ok: true }); }
function list(table, req, res) { const q = String(req.query.q || '').trim(); const estado = String(req.query.estado || 'Activo'); const where = []; const params = {}; if (estado !== 'todos') { where.push('estado=@estado'); params.estado = estado; } if (q) { where.push('(nombre_completo LIKE @q OR rut LIKE @q OR nombre LIKE @q OR codigo_instalacion LIKE @q OR comuna LIKE @q OR direccion LIKE @q)'); params.q = `%${q}%`; } const condition = where.length ? ' WHERE ' + where.join(' AND ') : ''; const total = db.prepare(`SELECT COUNT(*) AS total FROM ${table}${condition}`).get(params).total; const rows = db.prepare(`SELECT * FROM ${table}${condition} ORDER BY actualizado_en DESC`).all(params); res.json({ total, resultados: rows }); }
function deactivate(table, id, res) { const result = db.prepare(`UPDATE ${table} SET estado='Inactivo', actualizado_en=? WHERE id=?`).run(new Date().toISOString(), id); if (!result.changes) return res.status(404).json({ error: 'Registro no encontrado' }); res.json({ ok: true, estado: 'Inactivo' }); }
app.listen(process.env.PORT || 8787, () => console.log(`API disponible en http://localhost:${process.env.PORT || 8787}`));
