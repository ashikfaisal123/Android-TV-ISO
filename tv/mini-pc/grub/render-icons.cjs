/* Rebuild the GRUB icon and contrast-panel PNGs. Requires Inkscape.
 * The existing night.png is the user-selected wallpaper; never overwrite it.
 */
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const cp = require('node:child_process');
const target = process.argv[2] || __dirname;
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'arc-grub-'));
fs.mkdirSync(path.join(target, 'icons'), {recursive:true});
function png(name,w,h,body) {
  const svg = path.join(tmp,'asset.svg');
  fs.writeFileSync(svg, `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${body}</svg>`);
  cp.execFileSync('inkscape',[svg,'--export-type=png','--export-filename='+path.join(target,name)],{stdio:'ignore'});
}
const defs = [
  ['arc-tv','Android TV','ROOTED / BOOT SYSTEM','#63F0D1','<rect x="7" y="9" width="38" height="28" rx="4"/><path d="M17 45h18M26 37v8"/><path d="M22 16l12 7-12 7z" fill="currentColor" stroke="none"/>'],
  ['arc-fullscreen','Android TV','UNROOTED','#8BB5FF','<path d="M26 5 44 12v15c0 10-7 16-18 22C15 43 8 37 8 27V12z"/><rect x="18" y="23" width="16" height="13" rx="3"/><path d="M21 23v-5a5 5 0 0 1 10 0v5"/>'],
  ['arc-more','More options','RECOVERY &amp; SETTINGS','#FFD173','<rect x="7" y="7" width="15" height="15" rx="4" fill="currentColor" stroke="none"/><rect x="30" y="7" width="15" height="15" rx="4" fill="currentColor" stroke="none"/><rect x="7" y="30" width="15" height="15" rx="4" fill="currentColor" stroke="none"/><rect x="30" y="30" width="15" height="15" rx="4"/>'],
  ['arc-recovery','Recovery','BOOT TOOLS','#FF8DAE','<path d="M9 19a18 18 0 1 1 0 14M9 19V7m0 12h12"/><path d="M26 17v17m-8-8h16"/>'],
  ['arc-firmware','UEFI firmware','SYSTEM SETTINGS','#D3A5FF','<rect x="11" y="11" width="30" height="30" rx="5"/><rect x="20" y="20" width="12" height="12" rx="2"/><path d="M18 4v7m8-7v7m8-7v7M18 41v7m8-7v7m8-7v7M4 18h7m-7 8h7m-7 8h7m30-16h7m-7 8h7m-7 8h7"/>'],
  ['arc-original','Original menu','TEXT BOOT MENU','#C8E5FF','<rect x="6" y="10" width="40" height="32" rx="4"/><path d="m15 20 6 6-6 6m11 0h11"/>']
];
for (const [file,title,subtitle,tint,glyph] of defs) {
  png('icons/'+file+'.png',320,84,`
    <rect x="6" y="6" width="308" height="72" rx="15" fill="#091527" stroke="${tint}" stroke-opacity=".72" stroke-width="1.5"/>
    <rect x="13" y="13" width="58" height="58" rx="12" fill="${tint}" fill-opacity=".14"/>
    <g transform="translate(16 16)" color="${tint}" stroke="${tint}" stroke-width="3.1" fill="none" stroke-linecap="round" stroke-linejoin="round">${glyph}</g>
    <text x="84" y="37" fill="#F7FAFF" font-family="DejaVu Sans" font-weight="bold" font-size="22">${title}</text>
    <text x="85" y="59" fill="${tint}" font-family="DejaVu Sans" font-weight="bold" font-size="11.5" letter-spacing=".7">${subtitle}</text>
    <circle cx="299" cy="42" r="3.5" fill="${tint}"/>`);
}
png('focus_c.png',323,84,`<rect x="1.5" y="1.5" width="320" height="81" rx="18" fill="#56F6E1" fill-opacity=".18" stroke="#E7FFFA" stroke-width="3"/><rect x="5" y="5" width="313" height="74" rx="15" fill="none" stroke="#54FFE4" stroke-width="1.5"/>`);
const helpLine = (line,y,color) => `<text x="400" y="${y}" text-anchor="middle" fill="${color}" font-family="DejaVu Sans Mono" font-size="15" xml:space="preserve">${line}</text>`;
const panel = `<rect x="0.5" y="0.5" width="799" height="63" rx="12" fill="#081221" fill-opacity=".93" stroke="#BFD9EE" stroke-opacity=".34"/>`;
const line2 = helpLine('E  Edit boot options    C  GRUB console    Esc  Back from a submenu',51,'#BCD1E7');
png('help-panel.png',800,64,panel+helpLine('Up / Down  Move    Enter  Select    T  Boot TV    M  More options',23,'#F0F6FF')+line2);
png('help-panel-dual.png',800,64,panel+helpLine('Up / Down  Move    Enter  Select    T  Rooted    U  Unrooted    M  More options',23,'#F0F6FF')+line2);
png('recovery-help-panel.png',800,35,`<rect x="0.5" y="0.5" width="799" height="34" rx="10" fill="#081221" fill-opacity=".93" stroke="#BFD9EE" stroke-opacity=".34"/>`+helpLine('Up / Down  Move    Enter  Select    E  Edit    C  Console    Esc  Back',23,'#F0F6FF'));
png('recovery-panel_c.png',16,16,`<rect width="16" height="16" fill="#081221" fill-opacity=".94"/>`);
fs.rmSync(tmp,{recursive:true,force:true});
