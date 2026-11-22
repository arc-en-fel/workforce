import { PDFDocument, rgb } from "npm:pdf-lib@1.17.1";
import * as fontkit from "npm:fontkit@3.0.0";
export type PayrollItem = {
  id: string; source_hash: string; currency: string; currency_scale: number;
  gross: string; deductions: string; net: string;
  lines: { name: string; kind: string; amount: string }[];
  snapshot: { company: { name: string }; employee: { name: string; code: string };
    period_start: string; period_end: string; rounding: string;
    days: { date: string; effective_status: string; payable_units: string; paid_leave_units: string; unpaid_leave_units: string }[] };
};
export function money(value: string, scale: number): string {
  if (typeof value !== 'string' || !/^-?\d+(\.\d+)?$/.test(value) || !Number.isInteger(scale) || scale < 0 || scale > 4) throw new Error('INVALID_SNAPSHOT_AMOUNT');
  const [whole, fraction = ''] = value.split('.');
  if (/[1-9]/.test(fraction.slice(scale))) throw new Error('INVALID_SNAPSHOT_PRECISION');
  return whole + (scale ? '.' + fraction.padEnd(scale, '0').slice(0, scale) : '');
}
export async function renderPayslip(item: PayrollItem, finalizedAt: string, fontBytes: Uint8Array): Promise<Uint8Array> {
  const pdf = await PDFDocument.create(); pdf.registerFontkit(fontkit);
  const font = await pdf.embedFont(fontBytes, { subset: false });
  const supported = new Set(font.getCharacterSet());
  const created = new Date(finalizedAt);
  if (Number.isNaN(created.valueOf())) throw new Error('INVALID_FINALIZATION_TIME');
  pdf.setTitle('Workforce payslip'); pdf.setAuthor('Workforce'); pdf.setCreator('Workforce payroll');
  pdf.setCreationDate(created); pdf.setModificationDate(created);
  let page = pdf.addPage([595.28, 841.89]), y = 790;
  function line(value: unknown, size = 10) {
    const text = String(value).replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, '');
    for (const c of text) if (c !== '\n' && !supported.has(c.codePointAt(0)!)) throw new Error('UNSUPPORTED_PAYSLIP_SCRIPT');
    const wrap: string[] = [];
    for (const paragraph of text.split('\n')) {
      let current = '';
      for (const word of paragraph.split(/\s+/)) {
        const proposed = current ? current + ' ' + word : word;
        if (font.widthOfTextAtSize(proposed, size) <= 490) current = proposed;
        else {
          if (current) wrap.push(current); current = '';
          for (const c of word) { if (font.widthOfTextAtSize(current + c, size) > 490) { wrap.push(current); current = ''; } current += c; }
        }
      }
      wrap.push(current);
    }
    for (const row of wrap) {
      if (y < 60) { page = pdf.addPage([595.28, 841.89]); y = 790; }
      page.drawText(row, { x: 50, y, size, font, color: rgb(0.12, 0.18, 0.27) }); y -= size + 7;
    }
  }
  line('PAYSLIP', 20); line(item.snapshot.company.name, 15);
  line(`${item.snapshot.period_start} to ${item.snapshot.period_end}`);
  line(`${item.snapshot.employee.name} | ${item.snapshot.employee.code}`, 13); line('');
  line('EARNINGS AND DEDUCTIONS', 12);
  for (const row of item.lines) line(`${row.kind.toUpperCase()} | ${row.name} | ${item.currency} ${money(row.amount, item.currency_scale)}`);
  line(''); line(`Gross: ${item.currency} ${money(item.gross, item.currency_scale)}`, 12);
  line(`Deductions: ${item.currency} ${money(item.deductions, item.currency_scale)}`, 12);
  line(`Net salary: ${item.currency} ${money(item.net, item.currency_scale)}`, 15);
  line(item.snapshot.rounding, 9); line('Finalized payroll. Payment records are maintained separately.', 9);
  line(''); line('ATTENDANCE AND LEAVE BASIS', 12);
  for (const d of item.snapshot.days) line(`${d.date} | ${d.effective_status} | Payable ${d.payable_units} | Paid leave ${d.paid_leave_units} | Unpaid leave ${d.unpaid_leave_units}`, 9);
  line(''); line(`Payroll item: ${item.id}`, 8); line(`Snapshot reference: ${item.source_hash}`, 8);
  line(`Finalized: ${created.toISOString()}`, 8);
  return pdf.save();
}
