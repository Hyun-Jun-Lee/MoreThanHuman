/* 평소 게시물: DB 원문 3장 + 편집 질문 1장. 앱 소개 화면은 넣지 않아요. */
let regular;
const regularKinds={idiomatic_expression:'표현 속 숨은 뜻',collocation:'함께 쓰는 표현',register_contrast:'상황에 맞는 말투',homonym:'같은 단어, 다른 뜻',usage_contrast:'비슷하지만 다른 쓰임'};
const requiredText=(v)=>typeof v==='string'&&v.trim().length>0;
window.setRegularRecord=record=>{
 if(!regularKinds[record.content_type]||record.content_language!=='en'||record.explanation_language!=='ko')throw Error('지원하지 않는 평소 게시물 유형 또는 언어예요.');
 if(record.content_type==='idiomatic_expression'&&!requiredText(record.payload?.usage))throw Error('관용 표현에는 usage가 필요해요.');
 const items=record.content_type==='idiomatic_expression'?[record.payload]:record.payload?.items;
 if(!Array.isArray(items)||items.length!==(record.content_type==='idiomatic_expression'?1:2))throw Error('콘텐츠 항목 수가 맞지 않아요.');
 if(items.some(i=>!requiredText(i.expression)||!requiredText(i.example)||!requiredText(i.meaning||i.usage)))throw Error('표현·설명·예문이 필요해요.');
 if(!requiredText(record.marketing?.closing_question))throw Error('마무리 질문이 필요해요.');
 regular=record;window.renderRegularSlide(1);
};
window.renderRegularSlide=number=>{
 if(!Number.isInteger(number)||number<1||number>4)throw Error('평소 게시물은 1–4장이에요.');
 document.body.classList.remove('video');
 const p=regular.payload,items=regular.content_type==='idiomatic_expression'?[p]:p.items;
 const pair=items.length===2, title=regularKinds[regular.content_type];
 const label=i=>({formal:'격식 있는 표현',informal:'일상적인 표현',polite:'정중한 표현',casual:'편한 표현'}[i.label?.toLowerCase()]||i.label||'');
 const cover=regular.marketing.cover_title||[...new Set(items.map(i=>i.expression))].join('\n& ');
 const footer='<p class="regular-footer">오늘의 영어 한입, tomatalk <span>@bite_tomatalk</span></p>';
 const meanItems=items.map(i=>`<section class="meaning-box">${label(i)?`<p class="register-label">${esc(label(i))}</p>`:''}<h2 class="expression">${esc(i.expression)}</h2><p>${esc(i.meaning||i.usage)}</p></section>`).join('');
 const examples=items.map(i=>`<section class="bubble"><p class="example">${highlighted(i.example,i.expression)}</p>${i.example_translation?`<p class="translation">${esc(i.example_translation)}</p>`:''}</section>`).join('');
 const pages=[
 `<section class="page cover regular-cover"><p class="series-label">${esc(title)}</p><h1 data-fit="360">${esc(cover).replaceAll('\n','<br>')}</h1><img class="tomato" src="assets/1_bite_tomato.png" alt="토마토"><p class="handle">@bite_tomatalk</p></section>`,
 `<section class="page regular-page ${pair?'pair':''}"><span class="pill">Meaning</span><h1>${esc(title)}</h1><div class="regular-content">${meanItems}${!pair?`<section class="usage"><h2>언제 쓰나요?</h2><p>${esc(p.usage)}</p></section>`:''}</div>${footer}</section>`,
 `<section class="page regular-page ${pair?'pair':''}"><span class="pill">How to use</span><h1>이렇게 써요</h1><div class="regular-content">${examples}</div>${footer}</section>`,
 `<section class="page regular-close"><span class="pill">Your turn</span><h1>${esc(regular.marketing.closing_question).replaceAll('\n','<br>')}</h1><p class="prompt">${esc(regular.marketing.closing_prompt||'떠오르는 답을 댓글로 남겨주세요.')}</p><img class="close-tomato" src="assets/tomato_basket_leave_1.png" alt="토마토 바구니"><p class="closing-copy">오늘의 영어 한입, tomatalk</p><p class="handle">@bite_tomatalk</p></section>`
 ];
 canvas.innerHTML=pages[number-1];fitText();
 const content=canvas.querySelector('.regular-content');
 if(content){let size=1;while(content.getBoundingClientRect().bottom>1210&&size>.78){size-=.02;content.style.zoom=size;}}
};
window.regularCaption=()=>{
 const p=regular.payload,items=regular.content_type==='idiomatic_expression'?[p]:p.items;
 return [...new Set(items.map(i=>i.expression))].join(' / ')+' 🍅\n\n'+items.map(i=>`${i.expression}\n${i.meaning||i.usage}\n${i.example}\n${i.example_translation||''}`).join('\n\n')+'\n\n'+regular.marketing.closing_question.replaceAll('\n',' ')+'\n'+(regular.marketing.closing_prompt||'떠오르는 답을 댓글로 남겨주세요.')+'\n\n오늘의 영어 한입, tomatalk\n#tomatalk #토마톡 #영어표현 #영어공부\n';
};
