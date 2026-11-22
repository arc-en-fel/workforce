import { strict as assert } from 'node:assert';
import { PDFDocument } from 'npm:pdf-lib@1.17.1';
import { renderPayslip, money, type PayrollItem } from './pdf.ts';
import { handlePayslip, type PayslipDependencies } from './handler.ts';
const id='90000000-0000-4000-8000-000000000001';
const item:PayrollItem={id,source_hash:'synthetic-snapshot',currency:'INR',currency_scale:2,gross:'3235.0100',deductions:'310.0000',net:'2925.0100',lines:[{name:'Base salary',kind:'earning',amount:'2850.00'},{name:'Test allowance',kind:'earning',amount:'285.00'},{name:'Test bonus',kind:'earning',amount:'100.01'},{name:'Test deduction',kind:'deduction',amount:'310.00'}],snapshot:{company:{name:'Synthetic Test Company'},employee:{name:'\u092a\u0930\u0940\u0915\u094d\u0937\u0923 \u0915\u0930\u094d\u092e\u091a\u093e\u0930\u0940',code:'TEST-001'},period_start:'2020-10-01',period_end:'2020-10-31',rounding:'Component totals rounded half up; net = earnings minus deductions.',days:Array.from({length:31},(_,i)=>({date:'2020-10-'+String(i+1).padStart(2,'0'),effective_status:'present',payable_units:'1',paid_leave_units:'0',unpaid_leave_units:'0'}))}};
const font=()=>Deno.readFile(new URL('./fonts/NotoSansDevanagari.ttf',import.meta.url));
Deno.test('decimal display preserves amounts beyond IEEE-754 precision',()=>{
 assert.equal(money('9007199254740993.0100',2),'9007199254740993.01');assert.equal(money('1',4),'1.0000');assert.throws(()=>money('1.001',2));assert.throws(()=>money('NaN',2));
});
Deno.test('real PDF embeds Unicode font, paginates and retains immutable salary',async()=>{
 const bytes=await renderPayslip(item,'2020-11-01T00:00:00Z',await font());assert.equal(new TextDecoder().decode(bytes.slice(0,4)),'%PDF');
 const loaded=await PDFDocument.load(bytes);assert.ok(loaded.getPageCount()>=2);assert.equal(loaded.getTitle(),'Workforce payslip');
 await Deno.writeFile(new URL('../../../artifacts/payroll-synthetic-payslip.pdf',import.meta.url),bytes);
 assert.equal(item.net,'2925.0100');
});
Deno.test('unsupported scripts fail explicitly instead of corrupting employee names',async()=>{
 await assert.rejects(()=>renderPayslip({...item,snapshot:{...item.snapshot,employee:{name:'\u6d4b\u8bd5',code:'TEST'}}},'2020-11-01T00:00:00Z',awaitFont()),/UNSUPPORTED_PAYSLIP_SCRIPT/);
 function awaitFont():Uint8Array { return Deno.readFileSync(new URL('./fonts/NotoSansDevanagari.ttf',import.meta.url)); }
});
function deps():PayslipDependencies{return {authenticate:async()=>true,prepare:async()=>({object_name:'company/employee/item.pdf',finalized_at:'2020-11-01T00:00:00Z'}),item:async()=>item,exists:async()=>true,save:async()=>{},font};}
function request(body:unknown={item_id:id},token=true){return new Request('http://localhost/payslip',{method:'POST',headers:token?{Authorization:'Bearer synthetic-test-token'}:{},body:JSON.stringify(body)});}
Deno.test('missing and invalid authentication never reach payroll or Storage',async()=>{
 const d=deps();d.prepare=async()=>{throw new Error('must not run');};assert.equal((await handlePayslip(request({},false),d)).status,401);d.authenticate=async()=>false;assert.equal((await handlePayslip(request(),d)).status,401);
});
Deno.test('cached document still requires current caller authorization',async()=>{
 const d=deps();let storage=false;d.prepare=async()=>{throw new Error('FORBIDDEN');};d.exists=async()=>{storage=true;return true;};assert.equal((await handlePayslip(request(),d)).status,403);assert.equal(storage,false);
});
Deno.test('draft and malformed requests cannot create payslips',async()=>{
 const d=deps();d.prepare=async()=>{throw new Error('PAYROLL_NOT_FINALIZED');};assert.equal((await handlePayslip(request(),d)).status,409);assert.equal((await handlePayslip(request({item_id:'../foreign/file'}),d)).status,400);
});
Deno.test('object path comes from authorized metadata, never request input',async()=>{
 const r=await handlePayslip(request({item_id:id,object_name:'foreign/file.pdf',net:'999999'}),deps());assert.equal(r.status,200);assert.deepEqual(await r.json(),{object_name:'company/employee/item.pdf'});assert.equal(r.headers.get('Cache-Control'),'no-store');
});
Deno.test('generation errors return no salary, credentials or internal error details',async()=>{
 const d=deps();d.exists=async()=>{throw new Error('sensitive credential and salary');};const r=await handlePayslip(request(),d);assert.equal(r.status,503);assert.equal((await r.text()).includes('sensitive'),false);
});
