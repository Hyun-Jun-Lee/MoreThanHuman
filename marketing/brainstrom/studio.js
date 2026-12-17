const tomato = '../sns/templates/snack-carousel/assets/origin_tomato.png';
const bubble = (text, translation, mine = false) => `<div class="bubble ${mine ? 'mine' : ''}">${text}<small>${translation}</small></div>`;
const movieSlides = [
  {color:'#dfdbf0',body:`<h3>좋아하는 영화,<br>결말을 바꿀 수<br>있다면?</h3><p class="sub">엔딩 크레딧 뒤에 남은<br>내 이야기를 꺼내봐요.</p><div class="ticket">A DIFFERENT ENDING<strong>YOUR<br>VERSION.</strong><span>각본 · 나 / 언어 · 영어</span></div><img class="tomato" src="${tomato}" alt="">`},
  {color:'#f3efe7',body:`<h3>내가 작가라면<br>어떻게 끝낼까요?</h3><p class="sub">장면 하나를 떠올려보세요.<br>정해진 답은 없어요.</p><div class="choice"><em>01</em> 두 사람이 다시 만나요.</div><div class="choice"><em>02</em> 주인공이 도시를 떠나요.</div><div class="choice"><em>03</em> 전혀 다른 결말도 좋아요.</div>`},
  {color:'#dcebc8',body:`<h3>처음엔,<br>내 생각 한 문장.</h3><p class="sub">더 행복한 결말을 원했다면<br>이렇게 시작할 수 있어요.</p><p class="mini-label">내가 하고 싶은 말</p>${bubble('I wanted a<br>happier ending.','더 행복한 결말을 원했어요.',true)}<p class="sub">길게 설명하지 않아도 좋아요.<br>여기서 대화를 이어가요.</p>`},
  {color:'#f3efe7',body:`<h3>다음 질문에<br>상상을 더해요.</h3>${bubble('What would<br>you change?','어떻게 바꾸고 싶어요?')}${bubble('They meet again<br>years later.','몇 년 뒤에 다시 만나요.',true)}${bubble('What do they say?','서로 무슨 말을 하나요?')}<p class="mini-label">AI와 나누는 대화 예시</p>`},
  {color:'#dfdbf0',body:`<h3>오늘은<br>무슨 얘기가<br>하고 싶어요?</h3><p class="sub">영화 결말도, 요즘 빠진 취미도.<br>내가 고른 주제로 AI와 영어 대화.</p><div class="topic-field">내가 바꾸고 싶은 영화 결말</div><div class="poster-cta">tomatalk에서 내 주제로 시작하기</div><p class="mini-label">주제는 직접 입력해요 · 프로필 링크에서 만나보세요</p>`}
];
const series = {
  movie: {name:'이런 얘기도 영어로',episode:'내가 바꾸고 싶은 영화 결말',format:'SOCIAL SERIES / 5 CARDS',slides:movieSlides,editorial:document.querySelector('.editorial').innerHTML},
  taste: {name:'취향에는 이유가 있어',episode:'여행 첫날, 나의 첫 선택',format:'STORY POLL / 4 CARDS / 9:16',editorial:`<span class="tag">선택 → 이유 → 다음 질문</span><h3>여행의 시작도,<br>내 취향대로.</h3><p>첫 장에서 A 또는 B를 눌러보세요. 선택에 맞는 영어 답변과 후속 질문으로 이어져요.</p><ol><li>여행 첫날의 행동 고르기</li><li>내 선택에 이유 붙이기</li><li>다음 질문에 나만의 답 떠올리기</li><li>내 여행 스타일로 대화 시작하기</li></ol><div class="caption"><p class="eyebrow">스토리 운영 메모</p><p>1장은 인스타그램 투표 스티커로 게시해요. 후속 스토리에는 A·B 답변 예시를 모두 보여줘요.<br><br>이 HTML에서는 두 경로를 쉽게 비교하도록 선택한 답변만 보여줘요. 인스타그램 스토리가 개인별로 자동 분기되는 기능을 의미하지 않아요.<br><br>질문: 여행 첫날, 숙소에 짐을 풀었다면?<br>A. 바로 밖으로 나간다<br>B. 침대부터 누워본다<br><br>선택 뒤에는 ‘왜?’와 ‘그다음엔?’을 붙여요. 다른 선택도 가능해요.</p></div><p class="disclosure">투표는 이 페이지 안에서만 작동해요. 전송·집계되지 않아요. 영어 답변은 기획용 예시예요.</p>`},
  relay: {name:'한마디 다음에는',episode:'파스타에서 시작된 저녁 모임',format:'CONVERSATION / 5 CARDS',editorial:`<span class="tag">내 답변에서 이어지는 질문</span><h3>파스타 얘기가<br>친구와의 저녁까지.</h3><p>요리, 남은 소스, 친구를 초대한 저녁. 한 가지 주제가 내 답변에 따라 구체적인 이야기로 펼쳐져요.</p><ol><li>대화가 흘러간 방향 보여주기</li><li>짧은 첫 문장과 첫 질문</li><li>내 답변을 받아 이어지는 질문</li><li>새로운 이야기와 다음 질문</li><li>독자의 이야기로 연결하기</li></ol><div class="caption"><p class="eyebrow">게시글 캡션 초안</p><p>파스타를 만들었다는 한마디로 시작했어요.<br>소스가 남았다는 얘기를 하다가, 친구를 불러 함께 먹은 저녁까지 이야기하게 됐죠.<br><br>“I made pasta this weekend.”<br>오늘 있었던 일 하나를 영어로 꺼내보세요.<br>그다음 이야기는 내 답변에서 이어져요.<br><br>tomatalk에서 내 주제로 AI와 영어 대화.<br>프로필 링크에서 만나보세요.<br><br>#tomatalk #토마톡 #영어회화 #한마디다음에는</p></div><p class="disclosure">대화 흐름을 보여주는 기획용 예시예요. 최종 게시물에서는 실제 앱 대화로 교체해요.</p>`,slides:[
    {color:'#dfdbf0',body:`<h3>파스타 얘기가<br>친구와의<br>저녁까지.</h3><p class="sub">짧게 꺼낸 한마디.<br>다음 이야기는 어디로 갈까요?</p><div class="conversation-route"><span>파스타</span><b>↓</b><span>너무 많이 만든 소스</span><b>↓</b><span>친구와의 저녁</span></div>`},
    {color:'#dcebc8',body:`<h3>시작은<br>평범한 한마디.</h3>${bubble('I made pasta<br>this weekend.','주말에 파스타를 만들었어요.',true)}${bubble('How did it<br>turn out?','어떻게 됐어요?')}<p class="sub">내가 꺼낸 이야기에서<br>첫 질문이 이어져요.</p>`},
    {color:'#f3efe7',body:`<h3>내 답변이<br>다음 질문으로.</h3>${bubble('I made too<br>much sauce.','소스를 너무 많이 만들었어요.',true)}${bubble('What did you do<br>with the leftovers?','남은 소스는 어떻게 했어요?')}<p class="mini-label">앞서 말한 소스에서 이어지는 질문</p>`},
    {color:'#dcebc8',body:`<h3>어느새<br>새로운 이야기.</h3>${bubble('I invited a<br>friend over.','친구를 집에 초대했어요.',true)}${bubble('Did your friend<br>like the pasta?','친구가 파스타를 좋아했나요?')}<p class="sub">요리 얘기에서<br>함께 보낸 저녁 얘기로.</p>`},
    {color:'#dfdbf0',body:`<h3>오늘 있었던 일,<br>하나만 꺼내봐요.</h3><p class="sub">내가 좋아하는 것, 오늘 한 일.<br>다음 이야기는 내 답변에서 이어져요.</p><div class="topic-field">친구와 함께 먹은 주말 저녁</div><div class="poster-cta">tomatalk에서 내 주제로 시작하기</div><p class="mini-label">AI와 나누는 대화 예시 · 프로필 링크에서 만나보세요</p>`}
  ]}
};
let selectedSeries = 'movie', tasteChoice = null, slideIndex = 0;
function tasteSlides() {
  const outside = tasteChoice !== 'B';
  return [
    {color:'#dfdbf0',body:`<h3>여행 첫날,<br>숙소에 짐을<br>풀었다면?</h3><p class="sub">어떤 쪽에 가까워요?<br>아래에서 골라보세요.</p><div class="poll-options"><button data-choice="A" aria-pressed="${tasteChoice==='A'}"><strong>A</strong> 바로 밖으로 나간다</button><button data-choice="B" aria-pressed="${tasteChoice==='B'}"><strong>B</strong> 침대부터 누워본다</button></div><p class="mini-label">나만의 다른 답도 좋아요.<br>선택하면 다음 장으로 이동해요.</p>`},
    {color:'#f3efe7',body:`<h3>내 선택에는<br>이유가 있어요.</h3><p class="sub">${tasteChoice ? `선택 ${tasteChoice}` : '선택 전 · A 답변 예시'} · ${outside?'바로 밖으로 나간다면':'먼저 쉬고 싶다면'}</p>${bubble(outside?'I’d go out first.<br>I can rest later.':'I’d rest first.<br>It was a long flight.',outside?'먼저 나갈래요.<br>쉬는 건 나중에도 할 수 있으니까요.':'먼저 쉴래요.<br>비행이 길었거든요.',true)}<p class="sub">여러분은 어떤 이유인가요?<br>이 문장은 하나의 예시예요.</p>`},
    {color:'#dcebc8',body:`<h3>그럼,<br>그다음에는?</h3>${bubble(outside?'Where would<br>you go first?':'What would you do<br>after resting?',outside?'첫 목적지는 어디예요?':'쉬고 난 뒤에는 뭘 할 거예요?')}<p class="sub">${outside?'동네 카페? 바다? 골목 산책?<br>내가 가고 싶은 곳을 떠올려요.':'맛집 찾기? 야경 보기?<br>쉬고 난 뒤의 계획을 떠올려요.'}</p><p class="mini-label">정해진 답 없이, 내 이야기로 이어가요.</p>`},
    {color:'#dfdbf0',body:`<h3>내 여행 스타일,<br>영어로<br>이야기해봐요.</h3><p class="sub">하나를 고르고, 이유를 말하고.<br>내 답에서 다음 대화가 이어져요.</p><div class="topic-field">여행 첫날을 보내는 나만의 방식</div><div class="poster-cta">tomatalk에서 내 주제로 시작하기</div><p class="mini-label">주제를 직접 입력해요.<br>게시 시에는 스토리에 앱 안내 링크를 추가해요.</p>`}
  ];
}
function currentSlides() {return selectedSeries==='taste'?tasteSlides():series[selectedSeries].slides;}
const carousel = document.getElementById('carousel');
function showSlide(index) {
  const slides = currentSlides();
  slideIndex = (index + slides.length) % slides.length;
  carousel.style.background = slides[slideIndex].color;
  carousel.innerHTML = `<article class="feed-inner"><div class="label">${series[selectedSeries].name} / EP. 01</div>${slides[slideIndex].body}<div class="footer"><strong>tomatalk</strong><span>${String(slideIndex + 1).padStart(2,'0')} / ${String(slides.length).padStart(2,'0')}</span></div></article>`;
  document.querySelectorAll('#dots button').forEach((button,index) => button.setAttribute('aria-current', index === slideIndex));
  carousel.querySelectorAll('[data-choice]').forEach(button=>button.onclick=()=>{tasteChoice=button.dataset.choice;showSlide(1);document.getElementById('next').focus();});
}
function selectSeries(key) {
  selectedSeries=key;
  const item=series[key];
  document.getElementById('sample-title').textContent=item.name;
  document.getElementById('sample-format').textContent=item.format;
  document.getElementById('sample-episode').textContent=`EP. 01 · ${item.episode}`;
  document.querySelector('.editorial').innerHTML=item.editorial;
  carousel.classList.toggle('story',key==='taste');
  document.querySelectorAll('[data-series]').forEach(button=>button.setAttribute('aria-pressed',button.dataset.series===key));
  document.getElementById('dots').replaceChildren();
  currentSlides().forEach((_, index) => {const button = document.createElement('button');button.textContent = index + 1;button.setAttribute('aria-label',`${index+1}번 카드`);button.addEventListener('click',()=>showSlide(index));document.getElementById('dots').append(button);});
  showSlide(0);
}
document.querySelectorAll('[data-series]').forEach(button=>button.onclick=()=>selectSeries(button.dataset.series));
document.getElementById('prev').onclick = () => showSlide(slideIndex - 1);
document.getElementById('next').onclick = () => showSlide(slideIndex + 1);
selectSeries('movie');
const endCard = (headline) => `<img class="end-tomato" src="${tomato}" alt=""><div class="big-brand">toma<span>talk</span></div><p class="deck">${headline}</p><div class="poster-cta">내 주제로 시작하기</div>`;
const ads = {
  A:{name:'그 결말, 아직도 아쉬워요',angle:'A / 취향에 대한 공감 / 15초',duration:15,description:'영화의 결말에 대한 내 의견이 영어 대화로 이어져요. 하나의 관심사를 깊게 보여주는 안이에요.',note:'영화 장면 대신 직접 만든 엔딩 티켓을 써요. 사용자 발화와 AI의 후속 질문을 충분히 읽을 시간을 줘요.',scenes:[
    {start:0,end:3,title:'바꾸고 싶은 영화 결말',color:'#dfdbf0',html:`<p class="kicker">내가 다시 쓰는 엔딩</p><h3>그 영화,<br>결말을 바꿀 수<br>있다면?</h3><div class="ticket">THE END?<strong>NOT YET.</strong><span>내 버전은 지금부터.</span></div>`},
    {start:3,end:5,title:'주제를 직접 입력해요',color:'#f3efe7',html:`<h3>오늘 영어로<br>할 얘기는 이거.</h3><p class="deck">이야기하고 싶은 주제</p><div class="topic-field">내가 바꾸고 싶은<br>영화 결말<span aria-hidden="true">│</span></div>`},
    {start:5,end:8,title:'내 의견을 한 문장으로',color:'#dcebc8',html:`<p class="kicker">내 이야기의 첫 문장</p>${bubble('I wanted a<br>happier ending.','더 행복한 결말을 원했어요.',true)}`},
    {start:8,end:12,title:'내 말에 이어지는 질문',color:'#dcebc8',html:`<p class="kicker">AI와 영어로 이어가요</p>${bubble('I wanted a happier ending.','더 행복한 결말을 원했어요.',true)}<div class="delayed">${bubble('What would<br>you change?','어떻게 바꾸고 싶어요?')}</div>`},
    {start:12,end:15,title:'내 주제로 시작하기',color:'#dfdbf0',html:endCard('내가 고른 주제로,<br>AI와 영어 대화.')}
  ]},
  B:{name:'요즘 내 머릿속',angle:'B / 주제 선택의 자유 / 12초',duration:12,description:'취미, 여행, 음식. 머릿속에 있던 이야기를 직접 입력하고 영어로 대화해요.',note:'첫 장면의 메모는 광고 연출이에요. 앱의 기본 주제 선택 메뉴로 보이지 않도록 다음 장면에서 입력 화면으로 전환해요.',scenes:[
    {start:0,end:3,title:'하고 싶은 이야기를 떠올려요',color:'#dfdbf0',html:`<h3>요즘, 무슨 얘기가<br>하고 싶어요?</h3><div class="note-card">요즘 빠진 게임</div><div class="note-card">다음 여행</div><div class="note-card">주말에 만든 파스타</div>`},
    {start:3,end:5,title:'주제를 직접 적어요',color:'#f3efe7',html:`<h3>하고 싶은<br>얘기를 적고.</h3><p class="deck">이야기하고 싶은 주제</p><div class="topic-field">주말에 만든 파스타<span aria-hidden="true">│</span></div>`},
    {start:5,end:9,title:'내 일상으로 대화해요',color:'#dcebc8',html:`${bubble('I made pasta<br>this weekend.','주말에 파스타를 만들었어요.',true)}<div class="delayed">${bubble('How did it<br>turn out?','어떻게 됐어요?')}</div>`},
    {start:9,end:12,title:'내 주제로 시작하기',color:'#dfdbf0',html:endCard('내 이야기로 영어 회화.')}
  ]},
  C:{name:'취소된 약속',angle:'C / 일상의 작은 마음 / 15초',duration:15,description:'약속이 취소돼서 오히려 반가운 저녁. 거창하지 않은 오늘의 마음도 대화 주제가 돼요.',note:'취소 메시지는 연출이에요. 최종 영상은 잠옷·간식의 짧은 촬영 컷으로 일상의 감정을 더할 수 있어요.',scenes:[
    {start:0,end:3,title:'취소된 약속, 솔직한 마음',color:'#dfdbf0',html:`<div class="notification"><small>친구 · 방금</small>미안, 오늘 못 만날 것 같아.</div><h3>약속이 취소됐는데,<br>조금 좋았어요.</h3><p class="deck">잠옷도 입었고, 간식도 준비됐고.</p>`},
    {start:3,end:5,title:'오늘의 마음을 주제로',color:'#f3efe7',html:`<h3>이런 마음도<br>영어로.</h3><p class="deck">이야기하고 싶은 주제</p><div class="topic-field">갑자기 생긴<br>혼자만의 저녁<span aria-hidden="true">│</span></div>`},
    {start:5,end:9,title:'내 마음을 말해요',color:'#dcebc8',html:`<p class="kicker">오늘의 솔직한 한마디</p>${bubble('My plans got canceled.<br>I’m actually happy.','약속이 취소됐어요.<br>사실은 기분이 좋아요.',true)}`},
    {start:9,end:12,title:'이야기가 이어져요',color:'#dcebc8',html:`<p class="kicker">AI가 이어 묻는 말</p>${bubble('How will you spend<br>your evening?','저녁을 어떻게 보낼 거예요?')}<p class="deck">오늘 내 얘기가 영어 대화로.</p>`},
    {start:12,end:15,title:'내 주제로 시작하기',color:'#dfdbf0',html:endCard('오늘 내 얘기로,<br>AI와 영어 대화.')}
  ]},
  D:{name:'한마디 다음에는',angle:'D / 이어지는 대화 / 18초',duration:18,description:'파스타를 만들었다는 말에서 친구를 초대한 저녁까지. 내 답변을 받아 이어지는 질문을 보여줘요.',note:'한 장면에 대화 한 쌍만 보여줘요. 최종 영상에서는 실제 앱의 앞뒤 대화 맥락을 유지하고, 생략한 시간은 편집 컷으로 구분해요.',scenes:[
    {start:0,end:3,title:'파스타 얘기로 시작해요',color:'#dfdbf0',html:`<h3>파스타 얘기로<br>시작했어요.</h3><div class="topic-chip">내가 입력한 주제 · 주말 요리</div>${bubble('I made pasta<br>yesterday.','어제 파스타를 만들었어요.',true)}`},
    {start:3,end:7,title:'어땠는지 묻고 답해요',color:'#dcebc8',html:`${bubble('How did it<br>turn out?','어떻게 됐어요?')}<div class="delayed">${bubble('I made too much.','너무 많이 만들었어요.',true)}</div>`},
    {start:7,end:12,title:'내 답변에서 다음 이야기로',color:'#dcebc8',html:`${bubble('What did you do<br>with the leftovers?','남은 음식은 어떻게 했어요?')}<div class="delayed">${bubble('I invited a<br>friend over.','친구를 집에 초대했어요.',true)}</div>`},
    {start:12,end:15,title:'친구와 보낸 저녁까지',color:'#f3efe7',html:`<h3>어느새 친구와<br>보낸 저녁<br>얘기까지.</h3>${bubble('I invited a<br>friend over.','친구를 집에 초대했어요.',true)}`},
    {start:15,end:18,title:'내 주제로 시작하기',color:'#dfdbf0',html:endCard('내 말에서 이어지는<br>영어 대화.')}
  ]},
  E:{name:'내 취미 얘기는 좀 길어요',angle:'E / 좋아하는 주제로 말하기 / 15초',duration:15,description:'처음으로 5km를 쉬지 않고 달린 날. 좋아하는 취미와 나의 경험을 영어 대화로 가져와요.',note:'러닝 기록 카드는 촬영 전 그래픽 대체안이에요. 실제 사용자 기록이나 앱의 운동 기능이 아니에요. 최종 촬영에서는 러닝화·개인 기록을 보는 손으로 대체해요.',scenes:[
    {start:0,end:3,title:'말하고 싶은 나의 취미',color:'#dfdbf0',html:`<h3>러닝 얘기<br>시작하면,<br>조금 길어져요.</h3><div class="run-card"><span>MY FIRST NONSTOP RUN</span><strong>5<span>km</span></strong><div class="run-track" aria-hidden="true"></div><small>취미 장면 그래픽 · 예시 기록</small></div>`},
    {start:3,end:6,title:'내 경험을 직접 입력해요',color:'#f3efe7',html:`<h3>오늘은<br>이 얘기를 할래요.</h3><p class="deck">이야기하고 싶은 주제</p><div class="topic-field">처음으로 5km를<br>쉬지 않고 달린 날<span aria-hidden="true">│</span></div>`},
    {start:6,end:9,title:'영어로 꺼내는 내 경험',color:'#dcebc8',html:`<p class="kicker">내가 좋아하는 이야기</p>${bubble('I ran my first 5K<br>without stopping.','처음으로 쉬지 않고<br>5km를 달렸어요.',true)}`},
    {start:9,end:12,title:'그 순간의 기분까지',color:'#dcebc8',html:`<p class="kicker">AI와 이야기를 이어가요</p>${bubble('How did you feel<br>at the finish?','다 뛰고 나서 기분이 어땠어요?')}`},
    {start:12,end:15,title:'내 주제로 시작하기',color:'#dfdbf0',html:endCard('좋아하는 얘기를,<br>영어로도.')}
  ]}
};
let selected='A',position=0,playing=false,previousTimestamp=null,lastScene=-1;
const stage=document.getElementById('ad-stage'),seek=document.getElementById('seek'),play=document.getElementById('play');
function draw() {
  const ad=ads[selected];
  const index=ad.scenes.findIndex(scene=>position>=scene.start && position<scene.end);
  const sceneIndex=index===-1?ad.scenes.length-1:index;
  if(sceneIndex!==lastScene){
    const scene=ad.scenes[sceneIndex];stage.style.background=scene.color;
    stage.innerHTML=`<div class="ad-content"><div class="ad-brand">tomatalk</div><div class="enter" style="display:contents">${scene.html}</div><div class="concept-label">화면·대화 재구성 예시</div></div><div class="safe-guide" ${document.getElementById('safe').checked?'':'hidden'}></div>`;
    // 각 장면의 첫 시각 요소에만 짧은 등장 효과를 적용해요.
    stage.querySelector('.ad-content > .enter').classList.remove('enter');
    stage.querySelector('.ad-content > div:nth-child(2)').firstElementChild?.classList.add('enter');
    lastScene=sceneIndex;
  }
  document.querySelectorAll('.scene-button').forEach((button,index)=>button.setAttribute('aria-current',index===sceneIndex));
  document.getElementById('time').textContent=`${position.toFixed(1)} / ${ad.duration}초`;
  seek.value=position;play.textContent=playing?'일시정지':position>=ad.duration?'다시 재생':'재생';
}
function selectAd(key){
  selected=key;position=0;playing=false;lastScene=-1;previousTimestamp=null;
  const ad=ads[key];seek.max=ad.duration;
  document.getElementById('angle').textContent=ad.angle;document.getElementById('ad-name').textContent=ad.name;document.getElementById('ad-description').textContent=ad.description;document.getElementById('production-note').textContent=ad.note;
  document.querySelectorAll('[data-ad]').forEach(button=>button.setAttribute('aria-pressed',button.dataset.ad===key));
  const timeline=document.getElementById('timeline');timeline.replaceChildren();
  ad.scenes.forEach(scene=>{const button=document.createElement('button');button.className='scene-button';button.innerHTML=`<span>${scene.start}–${scene.end}초</span><strong>${scene.title}</strong>`;button.onclick=()=>{position=scene.start;playing=false;draw()};timeline.append(button)});draw();
}
document.querySelectorAll('[data-ad]').forEach(button=>button.onclick=()=>selectAd(button.dataset.ad));
play.onclick=()=>{if(position>=ads[selected].duration){position=0;lastScene=-1}playing=!playing;previousTimestamp=null;draw()};
document.getElementById('restart').onclick=()=>{position=0;lastScene=-1;playing=true;previousTimestamp=null;draw()};
seek.oninput=()=>{position=Number(seek.value);playing=false;draw()};
document.getElementById('safe').onchange=(event)=>{stage.querySelector('.safe-guide').hidden=!event.target.checked};
document.addEventListener('visibilitychange',()=>{if(document.hidden){playing=false;previousTimestamp=null;draw()}});
function tick(timestamp){if(playing && previousTimestamp!==null){position=Math.min(ads[selected].duration,position+(timestamp-previousTimestamp)/1000);if(position>=ads[selected].duration)playing=false;draw()}previousTimestamp=timestamp;requestAnimationFrame(tick)}
selectAd('A');requestAnimationFrame(tick);
