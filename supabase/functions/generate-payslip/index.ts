import { createClient } from 'npm:@supabase/supabase-js@2.98.0';
import { handlePayslip } from './handler.ts';
import type { PayrollItem } from './pdf.ts';
function key(dictionary: string, legacy: string): string | undefined {
  const raw=Deno.env.get(dictionary);if(!raw)return Deno.env.get(legacy);
  try{const value=JSON.parse(raw)[Deno.env.get('PAYSLIP_API_KEY_NAME')??'default'];return typeof value==='string'?value:undefined;}catch{return undefined;}
}
Deno.serve(async(request)=>{
  const url=Deno.env.get('SUPABASE_URL'),publicKey=key('SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY'),serviceKey=key('SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY');
  if(!url||!publicKey||!serviceKey)return new Response(JSON.stringify({error:'PAYSLIP_SERVICE_NOT_CONFIGURED'}),{status:503,headers:{'Content-Type':'application/json','Cache-Control':'no-store'}});
  const service=createClient(url,serviceKey,{auth:{persistSession:false,autoRefreshToken:false}});
  const caller=(authorization:string)=>createClient(url,publicKey,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
  return handlePayslip(request,{
    authenticate:async(token)=>{const {data,error}=await caller('Bearer '+token).auth.getUser(token);return !error&&!!data.user;},
    prepare:async(auth,id)=>{const {data,error}=await caller(auth).rpc('prepare_payroll_payslip',{p_item_id:id});if(error)throw new Error(error.code==='42501'?'FORBIDDEN':error.message==='PAYROLL_NOT_FINALIZED'?error.message:'UNAVAILABLE');return data;},
    item:async(auth,id)=>{const {data,error}=await caller(auth).rpc('get_payroll_item',{p_item_id:id});if(error)throw new Error('FORBIDDEN');return data as PayrollItem;},
    exists:async(name)=>{const {data,error}=await service.storage.from('workforce-payslips').exists(name);if(error)throw new Error('STORAGE_UNAVAILABLE');return data;},
    save:async(name,bytes)=>{const {error}=await service.storage.from('workforce-payslips').upload(name,bytes,{contentType:'application/pdf',upsert:false});if(error&&String(error.statusCode)!=='409')throw new Error('STORAGE_UNAVAILABLE');},
    font:()=>Deno.readFile(new URL('./fonts/NotoSansDevanagari.ttf',import.meta.url)),
  });
});
