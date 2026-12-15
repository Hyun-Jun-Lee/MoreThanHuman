/* DB 레코드의 payload를 같은 학습 카드·앱·위젯에 사용해요. */
const canvas = document.querySelector('#canvas');
const esc = value => String(value ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
let data;
function validate(record) {
  if (record.content_type !== 'idiomatic_expression' || record.content_language !== 'en' || record.explanation_language !== 'ko') throw new Error('v1은 영어→한국어 관용 표현만 지원해요.');
  for (const key of ['expression','meaning','usage','example']) if (typeof record.payload?.[key] !== 'string' || !record.payload[key].trim()) throw new Error(`payload.${key}가 필요해요.`);
  if (record.payload.example_translation != null && typeof record.payload.example_translation !== 'string') throw new Error('번역은 문자열이어야 해요.');
}
function highlighted(text, expression) {
  const pattern = expression.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const re = new RegExp(`(?<![A-Za-z])(${pattern})(?![A-Za-z])`, 'gi');
  let html='', last=0;
  for (const match of text.matchAll(re)) { html += esc(text.slice(last,match.index)) + `<mark>${esc(match[0])}</mark>`; last=match.index+match[0].length; }
  return html+esc(text.slice(last));
}
function snack() {
 const p=data.payload;
 return `<section class="snack"><header>표현 속 숨은 뜻<span>×</span></header><div class="core"><h2>${esc(p.expression)}</h2><p>${esc(p.meaning)}</p></div><h3>이렇게 써요</h3><p class="english">${esc(p.example)}</p>${p.example_translation?`<p class="trans">${esc(p.example_translation)}</p>`:''}<h3>언제 쓰나요?</h3><p>${esc(p.usage)}</p></section>`;
}
function phone(widget=false) {
 return `<div class="device ${widget?'home':''}"><div class="status">9:41<span>▮▮▮ ▰</span></div><div class="island"></div>${widget?`<div class="widget">${snack()}</div><p class="home-label">tomatalk</p><div class="home-icons"><i></i><i></i><i></i><i></i></div>`:`<img class="app-logo" src="assets/wordmark.png" alt="tomatalk"><img class="app-tomato" src="assets/1_bite_tomato.png" alt="토마토"><div class="bottom-nav"></div><div class="app-shade"></div><div class="app-card">${snack()}</div>`}<p class="reconstruction">${widget?'위젯':'앱'} 화면 재구성</p></div>`;
}
function fitText() {
 for (const el of canvas.querySelectorAll('[data-fit]')) {
   const max=Number(el.dataset.fit); let size=parseFloat(getComputedStyle(el).fontSize);
   while(el.scrollHeight>max && size>34){size-=2;el.style.fontSize=size+'px';}
 }
}
window.renderSlide = number => {
 document.body.classList.remove('video');
 const p=data.payload;
 const pages=[
 `<section class="page cover"><h1 data-fit="340">${esc(p.expression)}</h1><img class="tomato" src="assets/1_bite_tomato.png" alt="한입 토마토"><p class="handle">@bite_tomatalk</p></section>`,
 `<section class="page"><span class="pill">Meaning</span><h1>표현 속 숨은 뜻</h1><div class="meaning-box"><div class="expression" data-fit="170">${esc(p.expression)}</div><p>${esc(p.meaning)}</p></div><div class="usage"><h2>언제 쓰나요?</h2><p>${esc(p.usage)}</p></div><img class="brand" src="assets/wordmark.png" alt="tomatalk"></section>`,
 `<section class="page"><span class="pill">How to use</span><h1>이렇게 써요</h1><div class="bubble"><p class="example" data-fit="400">${highlighted(p.example,p.expression)}</p>${p.example_translation?`<p class="translation">${esc(p.example_translation)}</p>`:''}</div><div class="reply">···</div></section>`,
 `<section class="page"><span class="pill">Download</span><h1>직접 써보기</h1>${phone()}<p class="reconstruction">앱 화면 재구성</p></section>`,
 `<section class="page"><span class="pill">Widget (위젯)</span><h1>홈에서도 간단히</h1>${phone(true)}<p class="reconstruction">화면 재구성 · iOS 17 이상 · 로그인 후 이용</p></section>`,
 `<section class="page closing"><img src="assets/tomato_basket_leave_1.png" alt="바구니"><h1>오늘의 토마톡</h1><p>@bite_tomatalk</p></section>`
 ];
 if(!Number.isInteger(number)||number<1||number>6) throw new Error('장 번호는 1–6이에요.');
 canvas.innerHTML=pages[number-1];fitText();
};
window.renderTime = t => {
 document.body.classList.add('video');
 t=Math.max(0,Math.min(9.999,t));
 let i=t<2?0:t<4?1:t<7?2:t<9?3:4;
 let start=[0,2,4,7,9][i], local=t-start;
 let ease=1-Math.pow(1-Math.min(1,local/.45),3);
 const logo='<img class="logo" src="assets/wordmark.png" alt="tomatalk">';
 const p=data.payload;
 const content=[
 `${logo}<p class="kicker">TOMATO SNACKS</p><h1>토마토를<br>한입하면?</h1><img class="v-tomato motion" src="assets/tomato_basket.png" alt="바구니"><p class="v-note">오늘의 영어를 꺼내보세요.</p>`,
 `${logo}<p class="kicker">ONE BITE OF ENGLISH</p><h1>톡, 한입.<br>영어가 나와요.</h1><img class="v-tomato motion" src="assets/${local<.8?'origin_tomato':'1_bite_tomato'}.png" alt="한입 토마토">`,
 `${logo}<p class="kicker">표현 속 숨은 뜻</p><h1>${esc(data.marketing?.discovery_headline || "오늘 발견한\n영어 한입.").replaceAll("\n","<br>")}</h1><div class="word-card motion"><div class="expression">${esc(p.expression)}</div><p class="meaning-short">${esc(data.marketing?.short_meaning || p.meaning).replaceAll("\n","<br>")}</p></div><p class="v-note">뜻을 읽고, 예문으로 만나봐요.</p>`,
 `${logo}<h1>홈 화면에서도<br>영어 한입.</h1><div class="motion">${phone(true)}</div><p class="disclaimer">위젯 화면 재구성 · iOS 17 이상 · 로그인 후 이용</p>`,
 `<img class="end-logo" src="assets/wordmark.png" alt="tomatalk"><h1>일상에 영어 한입.</h1><img class="basket" src="assets/tomato_basket.png" alt="바구니"><div class="cta">tomatalk에서 시작해요 →</div>`
 ];
 canvas.innerHTML=`<section class="scene ${i===4?'end':''}">${content[i]}<div class="progress" style="width:${880*t/10}px"></div></section>`;
 const motion=canvas.querySelector('.motion');
 if(motion){motion.style.opacity=.65+.35*ease;motion.style.transform=`translateY(${(1-ease)*35}px) scale(${.96+.04*ease})`;}
 if(i===1&&local>=.8&&local<1.15)motion.style.transform=`rotate(${Math.sin((local-.8)*45)*3}deg)`;
};
window.setRecord = record => {validate(record);data=record;window.renderSlide(1);};
window.ready=(async()=>{
 const params=new URLSearchParams(location.search);const src=params.get('data')||'data/sample.json';
 const response=await fetch(src);if(!response.ok)throw new Error('콘텐츠를 읽지 못했어요.');
 window.setRecord(await response.json());await document.fonts.ready;
 if(params.has('video')){const start=performance.now();function tick(now){window.renderTime(((now-start)/1000)%10);requestAnimationFrame(tick)}requestAnimationFrame(tick)}else window.renderSlide(Number(params.get('slide')||1));
})();
// 긴 원문은 자르지 않고 렌더링 오류로 알려 검수 대상으로 남겨요.
window.checkLayout = () => {
 const issues=[];
 for(const el of canvas.querySelectorAll('.meaning-box,.usage,.bubble')){
   if(el.getBoundingClientRect().bottom>1220)issues.push('본문이 하단 영역과 겹쳐요. 문구나 템플릿 조정이 필요해요.');
 }
 for(const el of canvas.querySelectorAll('.expression,.example,.translation,.snack p,.snack h2')){
   if(el.scrollWidth>el.clientWidth+2)issues.push('텍스트 가로폭 초과');
 }
 if(issues.length)throw new Error([...new Set(issues)].join(' / '));
 return true;
};
