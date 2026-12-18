// Из корня проекта после npm install --prefix output/brand --no-save @resvg/resvg-js@2.6.2 pngjs@7
// NODE_PATH="$PWD/output/brand/node_modules" node design/brand/export.cjs
const fs = require('node:fs');
const { Resvg } = require('@resvg/resvg-js');
const { PNG } = require('pngjs');

const source = fs.readFileSync(__dirname + '/poluchka.svg', 'utf8');
const symbol = source.replace(/<rect [^>]+\/>/, '');
const tile = source.replace('<rect width="1024" height="1024" fill="url(#face)"/>',
  '<rect x="3" y="3" width="1018" height="1018" rx="226" fill="url(#face)" stroke="#50413B" stroke-width="6"/>');
const desktop = tile.replace('</defs>', `
  <filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">
    <feGaussianBlur stdDeviation="10"/>
  </filter></defs>
  <rect x="110" y="121" width="804" height="804" rx="175" fill="#000" opacity=".27" filter="url(#shadow)"/>
  <g transform="translate(100 100) scale(.8046875)">`).replace('</svg>', '</g></svg>');

function render(svg, size, opaque = false) {
  const img = new Resvg(svg, {fitTo:{mode:'width',value:size}}).render();
  if (!opaque) return img.asPng();
  return PNG.sync.write({width:size,height:size,data:Buffer.from(img.pixels)}, {colorType:2});
}
for (const os of ['macos','ios']) {
  const path = 'app/' + os + '/Runner/Assets.xcassets/AppIcon.appiconset/';
  const { images } = JSON.parse(fs.readFileSync(path+'Contents.json'));
  for (const {filename,size,scale} of images) {
    const pixels = parseFloat(size)*parseFloat(scale);
    fs.writeFileSync(path+filename, render(os==='ios'?source:desktop, pixels, os==='ios'));
  }
}
for (const [density,size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})) {
  fs.writeFileSync('app/android/app/src/main/res/mipmap-'+density+'/ic_launcher.png',render(tile,size));
}
const sizes=[16,24,32,48,64,128,256];
const header=Buffer.alloc(6+16*sizes.length);
header.writeUInt16LE(1,2);
header.writeUInt16LE(sizes.length,4);
let offset=header.length;
const images=sizes.map((size,i)=>{
  const data=render(tile,size);
  const pos=6+i*16;
  header[pos]=header[pos+1]=size%256;
  header.writeUInt16LE(1,pos+4);
  header.writeUInt16LE(32,pos+6);
  header.writeUInt32LE(data.length,pos+8);
  header.writeUInt32LE(offset,pos+12);
  offset+=data.length;
  return data;
});
fs.writeFileSync('app/windows/runner/resources/app_icon.ico',Buffer.concat([header,...images]));
fs.writeFileSync('app/assets/poluchka.png',render(symbol.replace('viewBox="0 0 1024 1024"','viewBox="176 176 672 672"'),256));
