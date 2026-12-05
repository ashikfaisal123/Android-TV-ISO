const { writeFileSync } = require('node:fs');
const { join } = require('node:path');

function section(name, contents) {
  const header = Buffer.alloc(8);
  header.write(name, 'ascii');
  header.writeUInt32BE(contents.length, 4);
  return Buffer.concat([header, contents]);
}

const word = Buffer.from([0, 1]);
const header = Buffer.concat([
  section('FILE', Buffer.from('PFF2')),
  section('NAME', Buffer.from('Arc Blank\0')),
  section('FAMI', Buffer.from('Arc Blank\0')),
  section('WEIG', Buffer.from('normal\0')),
  section('SLAN', Buffer.from('normal\0')),
  ...['PTSZ', 'MAXW', 'MAXH', 'ASCE', 'DESC'].map(name => section(name, word)),
]);
const index = Buffer.alloc(95 * 9);
const glyphOffset = header.length + 8 + index.length + 8;
for (let i = 0; i < 95; i++) {
  index.writeUInt32BE(32 + i, i * 9);
  index.writeUInt32BE(glyphOffset, i * 9 + 5);
}
// A one-pixel empty glyph with zero advance keeps the menu's natural width small.
const glyph = Buffer.from([0, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0]);
const dataHeader = Buffer.from([68, 65, 84, 65, 255, 255, 255, 255]);
writeFileSync(join(__dirname, 'theme', 'icon-only.pf2'),
  Buffer.concat([header, section('CHIX', index), dataHeader, glyph]));
