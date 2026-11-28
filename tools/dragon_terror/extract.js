// Uso: NODE_PATH=$(npm root -g) node extract.js [derecha|izquierda] salida.txt
// Rasteriza el dibujo canónico (draw.js) en Chromium (Playwright) y lo convierte a ASCII 232x103.
const { chromium } = require('playwright');
const fs = require('fs');
const lado = process.argv[2] || 'derecha', out = process.argv[3] || 'dragon.txt';
(async () => {
  const src = fs.readFileSync(__dirname + '/draw.js', 'utf8').replace('module.exports =', 'window.__d =');
  const b = await chromium.launch(); const pg = await b.newPage();
  await pg.setContent('<canvas id=c></canvas>'); await pg.addScriptTag({ content: src });
  const txt = await pg.evaluate((lado) => {
    const { dibujarDragonCanonico, BAYER_4X4, RAMPA_ASCII } = window.__d;
    const COLS = 232, ROWS = 103, c = document.getElementById('c'); c.width = COLS; c.height = ROWS;
    const g = c.getContext('2d', { willReadFrequently: true });
    if (lado === 'derecha') { g.translate(COLS, 0); g.scale(-1, 1); }
    dibujarDragonCanonico(g);
    const px = g.getImageData(0, 0, COLS, ROWS).data; let t = '';
    for (let y = 0; y < ROWS; y++) { let f = '';
      for (let x = 0; x < COLS; x++) { const lum = px[(y * COLS + x) * 4] / 255;
        if (lum < 0.045) { f += ' '; continue; }
        const d = (BAYER_4X4[y & 3][x & 3] - 0.5) * 0.14, l = Math.max(0.05, Math.min(1, lum + d));
        f += RAMPA_ASCII[Math.floor(l * (RAMPA_ASCII.length - 1))]; }
      t += f + '\n'; }
    return t; }, lado);
  fs.writeFileSync(out, txt); console.log(out, txt.split('\n').length - 1, 'filas'); await b.close();
})();
