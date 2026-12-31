export const normal = v => String(v ?? '').toLowerCase().normalize('NFD')
  .replace(/n\u0303/g,'ñ').replace(/[\u0300-\u036f]/g,'').replace(/\s+/g,' ').trim();
const code = v => ['','s/n','sn','sin codigo','-'].includes(normal(v)) ? '' : normal(v);
const claveCodigo = v => code(v).replace(/[\s-]/g,'');
function codigoHistorico(nombre) {
  const hc = nombre.match(/^(\d+)-hc\b/);
  if(hc) return 'hc'+hc[1];
  const token = nombre.match(/\((?:express )?([a-z]*-?\d+(?:-\d+)?)\)$/)
    ?? nombre.match(/^darkstore (j\d+(?:-\d+)?)\b/)
    ?? nombre.match(/^contec express (\d+)$/);
  return claveCodigo(token?.[1]);
}
export function iniciar(db) {
  db.pragma('foreign_keys = ON');
  if (!db.pragma('table_info(guardias)').some(c=>c.name==='instalacion_id'))
    db.exec('ALTER TABLE guardias ADD COLUMN instalacion_id INTEGER REFERENCES instalaciones(id) ON DELETE SET NULL');
  db.exec(`CREATE TABLE IF NOT EXISTS alias_instalacion(
    clave TEXT PRIMARY KEY, nombre TEXT NOT NULL, destino INTEGER NOT NULL REFERENCES instalaciones(id) ON DELETE CASCADE);
    CREATE TRIGGER IF NOT EXISTS cambio_asignacion AFTER UPDATE OF instalacion_asignada,codigo_instalacion ON guardias
    WHEN OLD.instalacion_asignada IS NOT NEW.instalacion_asignada OR OLD.codigo_instalacion IS NOT NEW.codigo_instalacion
    BEGIN UPDATE guardias SET instalacion_id=NULL WHERE id=NEW.id; END;`);
  const asignar=db.prepare('UPDATE guardias SET instalacion_id=? WHERE id=?');
  const guardar=db.prepare('INSERT INTO alias_instalacion VALUES (?,?,?)');
  function catalogo() {
    const sites=db.prepare('SELECT id,nombre,codigo_instalacion,comuna,direccion,estado,latitud,longitud FROM instalaciones').all();
    const aliases=db.prepare('SELECT * FROM alias_instalacion').all();
    for(const i of sites) i.alias=aliases.filter(a=>a.destino===i.id).map(a=>a.nombre);
    const byId=new Map(sites.map(i=>[i.id,i]));
    function resolve(g) {
      if(g.instalacion_id) return byId.get(g.instalacion_id);
      const c=code(g.codigo_instalacion), n=normal(g.instalacion_asignada);
      const names=sites.filter(i=>n && (normal(i.nombre)===n || i.alias.some(a=>normal(a)===n)));
      const matches=c ? sites.filter(i=>code(i.codigo_instalacion)===c) : names;
      if(matches.length!==1 || (names.length && !names.includes(matches[0]))) return;
      return matches[0];
    }
    function review(rows) {
      const groups=new Map();
      for(const g of rows) {
        const n=normal(g.instalacion_asignada);
        if(resolve(g) || !n || code(g.codigo_instalacion) || sites.some(i=>normal(i.nombre)===n)) continue;
        if(!groups.has(n)) groups.set(n,{nombre:g.instalacion_asignada,cantidad:0});
        groups.get(n).cantidad++;
      }
      return {pendientes:[...groups.values()],sitios:sites.filter(i=>i.estado==='Activo')};
    }
    function asignada(g) {
      const nombre=normal(g.instalacion_asignada);
      const codigo=claveCodigo(g.codigo_instalacion)||codigoHistorico(nombre);
      if(codigo){
        const matches=sites.filter(i=>claveCodigo(i.codigo_instalacion)===codigo);
        return matches.length===1 ? matches[0] : undefined;
      }
      return resolve({instalacion_asignada:nombre});
    }
    return {byId,resolve,review,sites,asignada};
  }
  const refresh=db.transaction(()=>{
    const cat=catalogo();
    for(const g of db.prepare('SELECT id,instalacion_asignada,codigo_instalacion FROM guardias WHERE instalacion_id IS NULL').all()){
      const site=cat.resolve(g);
      if(site) asignar.run(site.id,g.id);
    }
  });
  function apply(choices,rows) {
    const cat=catalogo();
    const allowed=new Set(cat.review(rows).pendientes.map(p=>normal(p.nombre)));
    if(!Array.isArray(choices)) throw Error('invalid');
    for(const {nombre,id} of choices){
      const key=normal(nombre);
      if(!allowed.delete(key)||cat.byId.get(id)?.estado!=='Activo') throw Error('invalid');
      guardar.run(key,nombre,id);
    }
    refresh();
  }
  const guards=()=>db.prepare('SELECT instalacion_id,instalacion_asignada,codigo_instalacion FROM guardias WHERE estado=\'Activo\'').all();
  refresh();
  return {catalogo,refresh,apply,guards};
}
