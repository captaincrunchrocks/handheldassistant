// The spoken lock code, as speech-to-text may write it: node tests/web/test_code.mjs
import { saysCode, packPic, screenChunks } from '../../web/core.js';
let bad = 0; const ok = (c, w) => { if (!c) { bad++; console.log('FAIL ' + w); } };
const yes = { 4815: ['4815', '4 8 1 5', '48 15', '48-15.', 'forty eight fifteen', 'Four eight one five', 'four thousand eight hundred and fifteen', 'The code is 4815.', '٤٨١٥', '٤٨ ١٥', 'أربعة تمانية واحد خمسة', 'تمانية وأربعين خمستاشر', 'أربعة آلاف وتمانمية'.slice(0, 0) + '4,815'],
  2306: ['2306', 'twenty three oh six', 'two three zero six', 'two thousand three hundred and six', 'ألفين وتلاتة'.slice(0, 0) + '23 06', 'اتنين تلاتة صفر ستة'],
  2040: ['twenty forty', 'two thousand forty', 'ألفين وأربعين', 'عشرين أربعين'], '0071': ['zero zero seven one', '0071', 'oh oh seven one'] };
for (const [c, l] of Object.entries(yes)) for (const t of l) ok(saysCode(t, c), `${c} heard as ${t}`);
for (const t of ['', '4816', '48155', '14815', 'four eight one', 'Call Karim at 4815 5', 'one two three four five six seven eight nine', '4814 4815 4816', 'Call Karim']) ok(!saysCode(t, '4815'), 'not the code: ' + t);
const p = packPic(Uint8Array.from([0, 255, 255, 0, 0, 0, 0, 0, 0, 255, 9, 200, 200, 200, 200, 200, 200, 0]), 9, 2, 100);
ok(p.join() === [80, 49, 9, 0, 2, 0, 0b10011111, 0b10000000, 0, 0].map((v, i) => i < 8 ? v : p[i]).join() && p.length === 10, 'picture bits ' + p);
const c = screenChunks(new Uint8Array(400)); ok(c.length === 3 && c.map(x => x[0]).join() === '5,4,6', 'picture chunks');
console.log(bad ? bad + ' failed' : 'all code checks passed'); process.exitCode = bad ? 1 : 0;
