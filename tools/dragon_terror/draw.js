// Dibujo canónico del dragón (generador de Pepe, canvas 232x103). Se usa desde extract.js.
const BAYER_4X4 = [[0/16,8/16,2/16,10/16],[12/16,4/16,14/16,6/16],[3/16,11/16,1/16,9/16],[15/16,7/16,13/16,5/16]];
const RAMPA_ASCII = " .'`^\",:;Il!i><~+_-?][}{1)(|\\/tfjrxnuvczXYUJCLQ0OZmwqpdbkhao*#S%MW&8%B@$";
function hash2D(x, y) { const n = Math.sin(x * 127.1 + y * 311.7) * 43758.5453123; return n - Math.floor(n); }
function dibujarDragonCanonico(g) {
  const W = 232, H = 103;
  g.fillStyle = '#000000'; g.fillRect(0, 0, W, H);
  for (let i = 0; i < 420; i++) {
    const rx = hash2D(i, 1.3), ry = hash2D(i, 7.9);
    const px = 95 + rx * 134, py = 18 + ry * 83;
    const distAlFuego = Math.abs((py - 52) - (px - 88) * 0.28);
    if (distAlFuego < 36 || (px < 85 && py > 25)) {
      const alpha = (1 - distAlFuego / 42) * 0.65;
      if (alpha > 0.08) {
        g.fillStyle = `rgba(255,255,255,${alpha.toFixed(2)})`;
        const sz = hash2D(i, 3.1) > 0.72 ? 1.4 : 0.85;
        g.fillRect(px, py, sz, sz);
      }
    }
  }
  g.save();
  const gradCuello = g.createLinearGradient(4, 98, 72, 34);
  gradCuello.addColorStop(0, '#303030'); gradCuello.addColorStop(0.35, '#8a8a8a');
  gradCuello.addColorStop(0.75, '#dadada'); gradCuello.addColorStop(1, '#686868');
  g.fillStyle = gradCuello;
  g.beginPath(); g.moveTo(2, 104); g.bezierCurveTo(6, 72, 16, 46, 36, 28); g.lineTo(74, 34);
  g.bezierCurveTo(64, 58, 62, 82, 74, 104); g.closePath(); g.fill(); g.clip();
  const sombraCuello = g.createLinearGradient(0, 60, 68, 55);
  sombraCuello.addColorStop(0, 'rgba(0,0,0,0.82)'); sombraCuello.addColorStop(0.55, 'rgba(0,0,0,0.18)');
  sombraCuello.addColorStop(1, 'rgba(255,255,255,0.25)');
  g.fillStyle = sombraCuello; g.fillRect(0, 20, 85, 86);
  for (let row = 0; row < 12; row++) {
    const yP = 48 + row * 5.2, xP = 52 + Math.sin(row * 0.45) * 4;
    g.fillStyle = row % 2 === 0 ? '#e8e8e8' : '#b8b8b8';
    g.beginPath(); g.ellipse(xP + 10, yP, 13, 3.2, -0.25, 0, Math.PI * 2); g.fill();
    g.strokeStyle = '#111111'; g.lineWidth = 1.1; g.stroke();
  }
  for (let sy = 28; sy < 104; sy += 4.6) {
    const offsetRow = (Math.floor(sy / 4.6) % 2) * 3.4;
    for (let sx = 4; sx < 68; sx += 6.8) {
      const jx = sx + offsetRow + (hash2D(sx, sy) - 0.5) * 1.4;
      const jy = sy + (hash2D(sy, sx) - 0.5) * 1.2;
      g.fillStyle = '#141414'; g.beginPath(); g.arc(jx, jy, 3.4, 0, Math.PI * 2); g.fill();
      const luz = 120 + Math.floor((jx / 70) * 125);
      g.fillStyle = `rgb(${luz},${luz},${luz})`; g.beginPath(); g.arc(jx + 0.6, jy - 0.5, 2.5, 0, Math.PI * 2); g.fill();
    }
  }
  g.restore();
  [[29,34,15,29,25,41],[23,44,9,41,19,52],[18,55,4,54,15,63],[14,67,1,68,12,75],[11,79,0,82,10,88],[9,91,0,95,8,100]]
  .forEach(([x1,y1,tx,ty,x2,y2]) => {
    const gEsp = g.createLinearGradient(tx, ty, x1, y1);
    gEsp.addColorStop(0, '#ffffff'); gEsp.addColorStop(0.6, '#999999'); gEsp.addColorStop(1, '#222222');
    g.fillStyle = gEsp; g.beginPath(); g.moveTo(x1, y1); g.lineTo(tx, ty); g.lineTo(x2, y2); g.closePath(); g.fill();
  });
  function trazarCuernoSegmentado(x0, y0, cx, cy, x1, y1, baseR) {
    const pasos = 18;
    for (let i = 0; i < pasos; i++) {
      const t1 = i / pasos, t2 = (i + 1) / pasos;
      const bx1 = (1-t1)*(1-t1)*x0 + 2*(1-t1)*t1*cx + t1*t1*x1, by1 = (1-t1)*(1-t1)*y0 + 2*(1-t1)*t1*cy + t1*t1*y1;
      const bx2 = (1-t2)*(1-t2)*x0 + 2*(1-t2)*t2*cx + t2*t2*x1, by2 = (1-t2)*(1-t2)*y0 + 2*(1-t2)*t2*cy + t2*t2*y1;
      const r = baseR * (1 - t1 * 0.88);
      g.strokeStyle = (i % 2 === 0) ? '#ffffff' : '#525252'; g.lineWidth = Math.max(1.2, r * 2); g.lineCap = 'round';
      g.beginPath(); g.moveTo(bx1, by1); g.lineTo(bx2, by2); g.stroke();
      g.strokeStyle = '#111111'; g.lineWidth = Math.max(0.8, r * 0.7);
      g.beginPath(); g.moveTo(bx1, by1 + r * 0.75); g.lineTo(bx2, by2 + r * 0.75); g.stroke();
    }
  }
  trazarCuernoSegmentado(64, 24, 44, 12, 23, 3, 4.6); trazarCuernoSegmentado(78, 24, 64, 11, 49, 3, 3.8);
  trazarCuernoSegmentado(56, 30, 34, 23, 14, 18, 3.3); trazarCuernoSegmentado(52, 39, 32, 38, 13, 37, 2.8);
  trazarCuernoSegmentado(54, 47, 36, 51, 20, 55, 2.3);
  g.fillStyle = '#050505'; g.beginPath(); g.moveTo(64, 42); g.lineTo(126, 42); g.lineTo(114, 76); g.lineTo(66, 68); g.closePath(); g.fill();
  const gradLengua = g.createLinearGradient(72, 54, 106, 68);
  gradLengua.addColorStop(0, '#444444'); gradLengua.addColorStop(0.5, '#cccccc'); gradLengua.addColorStop(1, '#ffffff');
  g.fillStyle = gradLengua; g.beginPath(); g.moveTo(70, 58); g.quadraticCurveTo(88, 52, 105, 66); g.quadraticCurveTo(92, 71, 72, 65); g.closePath(); g.fill();
  const gradCraneo = g.createLinearGradient(54, 18, 128, 44);
  gradCraneo.addColorStop(0, '#787878'); gradCraneo.addColorStop(0.45, '#f2f2f2'); gradCraneo.addColorStop(0.85, '#ffffff'); gradCraneo.addColorStop(1, '#a8a8a8');
  g.fillStyle = gradCraneo; g.beginPath(); g.moveTo(52, 29); g.lineTo(66, 20); g.lineTo(80, 17); g.lineTo(92, 23); g.lineTo(106, 24); g.lineTo(124, 30);
  g.quadraticCurveTo(131, 35, 127, 43); g.lineTo(112, 44); g.lineTo(95, 42); g.lineTo(76, 44); g.lineTo(56, 39); g.closePath(); g.fill();
  g.fillStyle = '#ffffff';
  [[72,20,77,13,83,20],[84,21,89,15,94,22],[98,24,103,18,107,25],[114,28,119,23,122,30]].forEach(([x1,y1,x2,y2,x3,y3]) => {
    g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.lineTo(x3, y3); g.fill(); });
  g.strokeStyle = '#181818'; g.lineWidth = 1.1;
  for (let i = 0; i < 6; i++) { g.beginPath(); g.moveTo(92 + i * 5.2, 26 + (i % 2)); g.quadraticCurveTo(94 + i * 5.2, 34, 90 + i * 5.2, 41); g.stroke(); }
  g.fillStyle = '#000000'; g.beginPath(); g.moveTo(67, 29); g.lineTo(84, 26); g.lineTo(87, 33); g.lineTo(72, 36); g.closePath(); g.fill();
  g.fillStyle = '#ffffff'; g.beginPath(); g.ellipse(77.5, 30.8, 5.2, 2.7, -0.18, 0, Math.PI * 2); g.fill();
  g.strokeStyle = '#ffffff'; g.lineWidth = 2.2; g.beginPath(); g.moveTo(66, 27); g.lineTo(85, 25); g.stroke();
  g.fillStyle = '#080808'; g.beginPath(); g.ellipse(119, 34.5, 3.2, 1.7, 0.25, 0, Math.PI * 2); g.fill();
  const gradMandibula = g.createLinearGradient(58, 52, 118, 78);
  gradMandibula.addColorStop(0, '#666666'); gradMandibula.addColorStop(0.5, '#dedede'); gradMandibula.addColorStop(1, '#ffffff');
  g.fillStyle = gradMandibula; g.beginPath(); g.moveTo(58, 49); g.lineTo(74, 54); g.lineTo(116, 70); g.quadraticCurveTo(119, 77, 110, 80);
  g.lineTo(76, 75); g.quadraticCurveTo(60, 69, 58, 49); g.closePath(); g.fill();
  g.fillStyle = '#dcdcdc';
  [[74,74,66,84,80,76],[83,76,78,87,89,78],[93,78,90,88,99,79],[102,79,102,87,108,80]].forEach(([x1,y1,x2,y2,x3,y3]) => {
    g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.lineTo(x3, y3); g.fill(); });
  g.fillStyle = '#ffffff';
  [[124,42,122,53,119,42],[117,42,115,50,112,42],[109,42,107,54,103,42],[100,42,98,49,95,42],[92,42,90,52,87,42],[83,42,81,48,78,42],
   [113,70,112,60,108,68],[105,67,104,59,100,65],[96,64,95,55,91,62],[88,61,87,54,83,59],[80,58,79,52,76,57]].forEach(([x1,y1,x2,y2,x3,y3]) => {
    g.beginPath(); g.moveTo(x1, y1); g.lineTo(x2, y2); g.lineTo(x3, y3); g.fill(); });
  const gradFuegoExt = g.createLinearGradient(86, 52, 228, 92);
  gradFuegoExt.addColorStop(0, 'rgba(255,255,255,0.95)'); gradFuegoExt.addColorStop(0.45, 'rgba(215,215,215,0.85)');
  gradFuegoExt.addColorStop(0.8, 'rgba(140,140,140,0.65)'); gradFuegoExt.addColorStop(1, 'rgba(40,40,40,0.15)');
  g.fillStyle = gradFuegoExt; g.beginPath(); g.moveTo(86, 48); g.bezierCurveTo(130, 50, 175, 58, 226, 54); g.lineTo(214, 67); g.lineTo(230, 74);
  g.lineTo(216, 84); g.lineTo(228, 97); g.bezierCurveTo(175, 99, 132, 82, 86, 61); g.closePath(); g.fill();
  const gradNuc = g.createLinearGradient(86, 52, 215, 86);
  gradNuc.addColorStop(0, '#ffffff'); gradNuc.addColorStop(0.65, '#f5f5f5'); gradNuc.addColorStop(1, '#9a9a9a');
  g.fillStyle = gradNuc; g.beginPath(); g.moveTo(86, 50); g.bezierCurveTo(126, 54, 166, 66, 214, 64); g.quadraticCurveTo(196, 73, 222, 82);
  g.quadraticCurveTo(194, 86, 216, 95); g.bezierCurveTo(168, 92, 128, 74, 86, 58); g.closePath(); g.fill();
  [[165,62,198,46,224,38,196,58],[182,68,212,54,230,50,206,68],[176,82,208,86,229,98,200,92],[140,74,168,88,194,99,162,84],[118,52,152,48,184,52,150,56]]
  .forEach(([x0,y0,cx1,cy1,x1,y1,cx2,cy2]) => {
    const gl = g.createLinearGradient(x0, y0, x1, y1);
    gl.addColorStop(0, '#ffffff'); gl.addColorStop(0.6, '#cccccc'); gl.addColorStop(1, '#222222');
    g.fillStyle = gl; g.beginPath(); g.moveTo(x0, y0); g.quadraticCurveTo(cx1, cy1, x1, y1); g.quadraticCurveTo(cx2, cy2, x0, y0); g.fill(); });
  for (let t = 0; t < 55; t++) {
    const tx = 104 + hash2D(t, 4.2) * 118, baseY = 53 + (tx - 88) * 0.27;
    const ty = baseY + (hash2D(t, 9.5) - 0.5) * 22, rad = 1.2 + hash2D(t, 2.7) * 2.6;
    g.fillStyle = `rgba(0, 0, 0, ${(0.25 + hash2D(t, 6.1) * 0.55).toFixed(2)})`;
    g.beginPath(); g.ellipse(tx, ty, rad * 1.8, rad * 0.85, 0.25, 0, Math.PI * 2); g.fill();
  }
}
module.exports = { dibujarDragonCanonico, BAYER_4X4, RAMPA_ASCII };
