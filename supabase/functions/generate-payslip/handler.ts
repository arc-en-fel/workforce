import { renderPayslip, type PayrollItem } from './pdf.ts';
export type PayslipDependencies = {
  authenticate: (token: string) => Promise<boolean>;
  prepare: (authorization: string, id: string) => Promise<{object_name: string; finalized_at: string}>;
  item: (authorization: string, id: string) => Promise<PayrollItem>;
  exists: (name: string) => Promise<boolean>;
  save: (name: string, bytes: Uint8Array) => Promise<void>;
  font: () => Promise<Uint8Array>;
};
const response=(status:number,body:Record<string,unknown>)=>new Response(JSON.stringify(body),{status,headers:{'Content-Type':'application/json','Cache-Control':'no-store'}});
export async function handlePayslip(request: Request, deps: PayslipDependencies): Promise<Response> {
  if (request.method !== 'POST') return response(405,{error:'METHOD_NOT_ALLOWED'});
  const authorization=request.headers.get('Authorization');
  if (!authorization?.startsWith('Bearer ') || !(await deps.authenticate(authorization.slice(7)))) return response(401,{error:'UNAUTHENTICATED'});
  let body: {item_id?: unknown};
  try {const text=await request.text();if(text.length>4096)return response(413,{error:'REQUEST_TOO_LARGE'});body=JSON.parse(text);if(!body||Array.isArray(body))throw new Error();}
  catch {return response(400,{error:'INVALID_REQUEST'});}
  if(typeof body.item_id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(body.item_id))return response(400,{error:'INVALID_ITEM'});
  try {
    // Authorize via caller JWT on EVERY request, including cached documents.
    const metadata=await deps.prepare(authorization,body.item_id);
    const item=await deps.item(authorization,body.item_id);
    if(!(await deps.exists(metadata.object_name))) {
      const bytes=await renderPayslip(item,metadata.finalized_at,await deps.font());
      await deps.save(metadata.object_name,bytes);
    }
    return response(200,{object_name:metadata.object_name});
  } catch(e) {
    const message=e instanceof Error?e.message:'';
    if(message==='FORBIDDEN')return response(403,{error:'NOT_FOUND_OR_FORBIDDEN'});
    if(message==='PAYROLL_NOT_FINALIZED')return response(409,{error:'PAYROLL_NOT_FINALIZED'});
    if(message==='UNSUPPORTED_PAYSLIP_SCRIPT')return response(422,{error:'UNSUPPORTED_PAYSLIP_SCRIPT'});
    return response(503,{error:'PAYSLIP_UNAVAILABLE'});
  }
}
