/** 로컬 Chrome CDP와 FFmpeg로 PNG 및 10초 무음 MP4를 내보내요. 외부 패키지는 없어요. */
import {spawn,spawnSync} from 'node:child_process';
import {mkdtemp,readFile,writeFile,mkdir,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {createServer} from 'node:http';
const root=path.dirname(fileURLToPath(import.meta.url));
const args=process.argv.slice(2);const value=(name,fallback)=>args.includes(name)?args[args.indexOf(name)+1]:fallback;
const input=path.resolve(value('--data',path.join(root,'data/sample.json')));
const output=path.resolve(value('--out',path.join(root,'exports')));
const regularMode=args.includes('--regular');
const onlySlides=regularMode||args.includes('--slides-only');
const slideNumbers=Array.from({length:regularMode?4:6},(_,i)=>i+1);
const record=JSON.parse(await readFile(input,'utf8'));
const postDir = args.includes('--post') ? path.resolve(value('--post')) : null;
if (postDir && (!onlySlides || args.includes('--out'))) {
 throw Error('--post requires --regular or --slides-only and cannot be combined with --out');
}
const sourceDir = postDir ? path.join(postDir,'source') : output;
const uploadDir = postDir ? path.join(postDir,'upload') : output;
const sampleAd = !postDir && !args.includes('--out');
const adDir = path.resolve(root,'../../ads/snack-widget-10s');
const videoDir = sampleAd ? path.join(adDir,'upload') : output;
const sceneDir = sampleAd ? path.join(adDir,'source') : output;
const slideName = n => (postDir ? '' : 'slide-') + String(n).padStart(2,'0') + '.png';
const videoName = 'tomatalk-snack-10s.mp4';
await Promise.all([uploadDir,sourceDir,...(onlySlides ? [] : [videoDir,sceneDir])].map(dir=>mkdir(dir,{recursive:true})));
const temp=await mkdtemp(path.join(tmpdir(),'tomatalk-render-'));
const server=createServer(async(req,res)=>{try{const url=new URL(req.url,'http://localhost');let rel=decodeURIComponent(url.pathname).replace(/^\//,'')||'index.html';const file=path.resolve(root,rel);if(!file.startsWith(root+path.sep))throw Error('Invalid path');const type={'.html':'text/html','.js':'text/javascript','.css':'text/css','.png':'image/png','.json':'application/json','.ttf':'font/ttf'}[path.extname(file)]||'application/octet-stream';const bytes=await readFile(file);res.writeHead(200,{'Content-Type':type});res.end(bytes);}catch{res.writeHead(404);res.end();}});
await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
let chrome,ws;
try{
 chrome=spawn(process.env.CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless','--disable-gpu','--no-first-run','--no-default-browser-check',`--user-data-dir=${temp}/profile`,'--remote-debugging-port=0','about:blank'],{stdio:['ignore','ignore','pipe']});
 const endpoint=await new Promise((resolve,reject)=>{let log='';const timer=setTimeout(()=>reject(Error('Chrome start timeout')),15000);chrome.on('error',reject);chrome.stderr.on('data',chunk=>{log+=chunk;const m=log.match(/DevTools listening on (ws:\/\/[^\s]+)/);if(m){clearTimeout(timer);resolve(m[1]);}});});
 ws=new WebSocket(endpoint);await new Promise((resolve,reject)=>{ws.onopen=resolve;ws.onerror=reject;});
 let seq=0;const pending=new Map();
 ws.onmessage=e=>{const msg=JSON.parse(e.data);if(msg.id&&pending.has(msg.id)){const p=pending.get(msg.id);clearTimeout(p.timer);pending.delete(msg.id);msg.error?p.reject(Error(JSON.stringify(msg.error))):p.resolve(msg.result);}};
 const call=(method,params={},sessionId)=>new Promise((resolve,reject)=>{const id=++seq;const timer=setTimeout(()=>{pending.delete(id);reject(Error(`CDP timeout: ${method}`));},30000);pending.set(id,{resolve,reject,timer});ws.send(JSON.stringify({id,method,params,sessionId}));});
 const target=await call('Target.createTarget',{url:'about:blank'});const {sessionId}=await call('Target.attachToTarget',{targetId:target.targetId,flatten:true});
 const c=(method,params)=>call(method,params,sessionId);
 const evaluate=async expression=>{const r=await c('Runtime.evaluate',{expression,awaitPromise:true,returnByValue:true});if(r.exceptionDetails)throw Error(JSON.stringify(r.exceptionDetails));return r.result.value;};
 await c('Page.enable');await c('Emulation.setDeviceMetricsOverride',{width:1080,height:1420,deviceScaleFactor:1,mobile:false});
 await c('Page.navigate',{url:`http://127.0.0.1:${server.address().port}/`});
 await evaluate('new Promise(resolve=>document.readyState==="complete"?resolve():addEventListener("load",resolve,{once:true}))');
 await evaluate('window.ready');await evaluate(`window.${regularMode?"setRegularRecord":"setRecord"}(${JSON.stringify(record)})`);
 const capture=async(file)=>{await evaluate('Promise.all([...document.images].map(i=>i.decode()))');const {data}=await c('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});await writeFile(file,Buffer.from(data,'base64'));};
 for(const n of slideNumbers){await evaluate(`window.${regularMode?"renderRegularSlide":"renderSlide"}(${n})`);await evaluate("window.checkLayout()");await capture(path.join(uploadDir,slideName(n)));}
 await writeFile(path.join(sourceDir,postDir ? 'rendered-record.json' : 'source.json'),JSON.stringify(record,null,2)+'\n');
 console.log(`${slideNumbers.length}장 PNG 출력 완료`);
 const gallery=`<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>tomatalk 제작 미리보기</title><style>body{font-family:system-ui;margin:32px;background:#f2efe8}main{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:20px;max-width:1050px}img{width:100%;display:block}figure{margin:0}figcaption{margin:10px 0}video{width:320px;max-width:100%}a{color:#111}</style><h1>tomatalk · 스낵 템플릿</h1><main>${slideNumbers.map(n=>`<figure><a href="${path.relative(sourceDir,path.join(uploadDir,slideName(n)))}"><img src="${path.relative(sourceDir,path.join(uploadDir,slideName(n)))}" alt="${n}장"></a><figcaption>0${n}</figcaption></figure>`).join('')}</main>${onlySlides?'':`<h2>10초 무음 광고 영상</h2><video controls loop muted playsinline src="${path.relative(sourceDir,path.join(videoDir,videoName))}"></video>`}</html>`;
 await writeFile(path.join(sourceDir,'preview.html'),gallery);
 await writeFile(path.join(uploadDir,'caption.txt'),regularMode?await evaluate('window.regularCaption()'):`${record.payload.expression} 🍅\n\n${record.payload.meaning}\n\n${record.payload.example}\n${record.payload.example_translation||''}\n\n오늘의 영어 한입, tomatalk.\n#토마톡 #tomatalk #영어표현\n`);

 if(!onlySlides){
  await mkdir(`${temp}/frames`);await c('Emulation.setDeviceMetricsOverride',{width:1080,height:1920,deviceScaleFactor:1,mobile:false});
  for(let n=0;n<300;n++){await evaluate(`window.renderTime(${n/30})`);await capture(`${temp}/frames/${String(n).padStart(4,'0')}.png`);if(n%60===0)console.log(`영상 렌더링 ${n}/300`);}
  const result=spawnSync('ffmpeg',['-y','-loglevel','error','-framerate','30','-i',`${temp}/frames/%04d.png`,'-c:v','libx264','-crf','19','-preset','medium','-pix_fmt','yuv420p','-an','-movflags','+faststart',path.join(videoDir,videoName)],{encoding:'utf8'});if(result.status!==0)throw Error(result.stderr);
  for(const [n,t] of [0.8,2.9,5,8,9.5].entries()){await evaluate(`window.renderTime(${t})`);await capture(path.join(sceneDir,`video-scene-${n+1}.png`));}
  console.log('10초 무음 MP4 출력 완료');
 }
}finally{ws?.close();chrome?.kill();server.closeAllConnections();server.close();await new Promise(resolve=>setTimeout(resolve,500));await rm(temp,{recursive:true,force:true,maxRetries:3,retryDelay:500});}
