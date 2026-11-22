import { PGlite } from '@electric-sql/pglite';
import { readdir,readFile } from 'node:fs/promises';
const db=new PGlite();
await db.exec(await readFile('scripts/db/auth-shim.sql','utf8'));
for (const name of (await readdir('supabase/migrations')).filter(x=>x.endsWith('.sql')).sort()) {
 const sql=await readFile('supabase/migrations/'+name,'utf8');
 try { await db.exec(sql); } catch(e) {
  console.log(name,e.message,'position',e.position,'internal',e.internalPosition);
  const text=e.internalQuery??sql,pos=Number(e.internalPosition??e.position??0);
  console.log(text.slice(Math.max(0,pos-260),pos+150));break;
 }
}
await db.close();
