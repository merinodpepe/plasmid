const {chromium}=require('playwright');const fs=require('fs');
(async()=>{
 const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist','--allow-file-access-from-files']});
 const pal={p:'#a6c8ff',s:'#bcc7dc',t:'#dabce2',bg:'#111418'};
 const mask='data:image/png;base64,'+fs.readFileSync('mask.png').toString('base64');
 async function shot(kind,W,H,file,frames,opts){
  const pg=await b.newPage({viewport:{width:W,height:H}});
  pg.on('pageerror',e=>console.log(kind,'ERR',e));
  await pg.goto('file://'+process.cwd()+'/page.html');
  const src=fs.readFileSync(kind+'.frag.es','utf8');
  await pg.evaluate(([k,W,H,s,m])=>setup(k,W,H,s,m),[kind,W,H,src,kind==='dragon'?mask:null]);
  for(const [i,f] of frames.entries()){
    await pg.evaluate(o=>draw(o),{...pal,...opts,...f});
    await pg.locator('#c').screenshot({path:file.replace('%',i)});
  }
  await pg.close();
 };
 await shot('helix',1920,1080,'o2/helix_%.png',[{time:5},{time:25},{time:60}],{});
 // dragón: 79+3 x 30 celdas, celda 1:2
 const cols=83,rows=38,H=900,W=Math.round(H*cols/(rows*2));
 await shot('dragon',W,H,'o2/dragon_save_%.png',[{time:0.5,level:1},{time:1.5,level:1}],{});
 await shot('dragon',W,H,'o2/dragon_full_%.png',[{time:2,level:2},{time:5,level:2},{time:8,level:2}],{});
 // GIFs: frames
 const fr=[];for(let i=0;i<36;i++)fr.push({time:i/12,level:2});
 await shot('dragon',W,H,'f2/dragon_%.png',fr,{});
 const fh=[];for(let i=0;i<40;i++)fh.push({time:i*0.5});
 await shot('helix',960,540,'f2/helix_%.png',fh,{});
 await b.close();
})().catch(e=>{console.error(e);process.exit(1)});
