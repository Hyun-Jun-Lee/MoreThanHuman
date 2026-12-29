const page = document.body.dataset.page;
let csrfToken = '';

async function request(path, options = {}) {
  const response = await fetch(path, { credentials: 'same-origin', ...options });
  const payload = await response.json().catch(() => ({}));
  if (response.status === 401) {
    window.location.assign('/admin');
    throw new Error('관리자 세션이 만료됐어요.');
  }
  if (!response.ok) {
    const detail = payload.detail ?? payload.error;
    throw new Error(typeof detail === 'string' ? detail : '요청을 처리하지 못했어요.');
  }
  return payload.data;
}

async function write(path, method, body) {
  return request(path, {
    method,
    headers: { 'Content-Type': 'application/json', 'X-CSRF-Token': csrfToken },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

function showError(element, error) {
  element.textContent = error.message || '요청을 처리하지 못했어요.';
  element.hidden = false;
}

function clearError(element) {
  element.textContent = '';
  element.hidden = true;
}

function formatTime(value, dateOnly = false) {
  if (!value) return '기한 없음';
  const normalized = /(?:Z|[+-]\d\d:\d\d)$/.test(value) ? value : `${value}Z`;
  const date = new Date(normalized);
  return Number.isNaN(date.getTime()) ? '시각 확인 필요' : new Intl.DateTimeFormat('ko-KR', {
    timeZone: 'Asia/Seoul', year: 'numeric', month: 'short', day: 'numeric', ...(dateOnly ? {} : {hour: '2-digit', minute: '2-digit'}),
  }).format(date);
}

function planName(plan) {
  return { member: '회원', guest: '게스트', admin: '관리자' }[plan] ?? '—';
}


async function initializeSession() {
  const state = await request('/api/admin/access/status/');
  csrfToken = state.csrf_token;
  return state;
}

async function logout() {
  const error = document.getElementById('global-error');
  const button = document.getElementById('logout');
  clearError(error);
  button.disabled = true;
  try {
    if (!csrfToken) await initializeSession();
    await write('/api/admin/access/logout/', 'POST');
    window.location.assign('/admin/login');
  } catch (cause) {
    showError(error, cause);
    button.disabled = false;
  }
}

document.getElementById('logout')?.addEventListener('click', logout);

if (page === 'login') {
  const form = document.getElementById('code-form');
  const error = document.getElementById('entry-error');
  const button = form.querySelector('button[type=submit]');
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    clearError(error);
    button.disabled = true;
    try {
      const state = await request('/api/admin/access/verify/', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code: form.elements.code.value }),
      });
      csrfToken = state.csrf_token;
      form.elements.code.value = '';
      window.location.assign('/admin/analytics');
    } catch (cause) {
      showError(error, cause);
    } finally {
      button.disabled = false;
    }
  });
}

if (page === 'dashboard') {
  const filters = document.getElementById('filters');
  const initialFilters = new URLSearchParams(location.search);
  for (const field of filters.elements) {
    if (field.name && initialFilters.has(field.name)) field.value = initialFilters.get(field.name);
  }
  const list = document.getElementById('user-list');
  const listError = document.getElementById('list-error');
  const detailError = document.getElementById('detail-error');
  const grantForm = document.getElementById('grant-form');
  const limit = 20;
  const requestedPage = Number(initialFilters.get('page'));
  const offset = Number.isSafeInteger(requestedPage) && requestedPage > 0 ? (requestedPage - 1) * limit : 0;
  let total = 0;
  const selectedId = initialFilters.get('user');
  const listUrl = new URL(location.href);
  listUrl.searchParams.delete('user');
  listUrl.hash = '';
  document.body.classList.toggle('user-detail-open', Boolean(selectedId));
  const backLink = document.getElementById('back-to-users');
  backLink.href = listUrl.pathname + listUrl.search;
  if (selectedId) backLink.hash = 'member-' + selectedId;
  function selectedUrl(id) {
    const url = new URL(listUrl);
    url.searchParams.set('user', id);
    return url;
  }
  let historyOffset = 0;
  let usersRequestId = 0;
  let detailRequestId = 0;
  let historyRequestId = 0;
  let mutationInFlight = false;
  let pendingGrant = null;

  function addText(parent, tag, value, className) {
    const element = document.createElement(tag);
    element.textContent = value ?? '';
    if (className) element.className = className;
    parent.appendChild(element);
    return element;
  }

  function renderUsers(users) {
    list.replaceChildren();
    if (!users.length) {
      addText(list, 'p', '조건에 맞는 사용자가 없어요.', 'empty');
    }
    for (const user of users) {
      const row = document.createElement('a');
      row.id = 'member-' + user.id;
      row.href = selectedUrl(user.id).href;
      if (selectedId === user.id) row.setAttribute('aria-current', 'true');
      row.className = `user-row${selectedId === user.id ? ' selected' : ''}`;
      const person = document.createElement('span');
      addText(person, 'strong', user.nickname || user.name || user.email || '게스트');
      addText(person, 'small', user.email || user.id);
      addText(person, 'small', '가입 ' + formatTime(user.created_at, true));
      if (user.used_turns != null) addText(person, 'small', '사용한 대화권 ' + user.used_turns + '회');
      addText(person, 'small', user.has_purchase ? '구매 있음' : '구매 없음', 'user-purchase');
      row.appendChild(person);
      addText(row, 'span', user.is_admin ? 'ADMIN' : planName(user.is_guest ? 'guest' : 'member'),
        `plan-pill${user.is_admin ? ' admin' : ''}`);
      row.addEventListener('click', () => {
        sessionStorage.setItem('admin-list-position', JSON.stringify({
          url: listUrl.href, top: list.scrollTop, pageY: window.scrollY,
        }));
      });
      list.appendChild(row);
    }
  }

  async function loadUsers() {
    const requestId = ++usersRequestId;
    const requestedOffset = offset;
    clearError(listError);
    list.replaceChildren();
    addText(list, 'p', '사용자를 불러오는 중이에요.', 'empty');
    const params = new URLSearchParams({ summary: 'true', limit: String(limit), offset: String(requestedOffset) });
    for (const key of ['q', 'is_admin', 'is_guest', 'has_purchase', 'sort', 'start', 'end']) {
      const value = filters.elements[key].value.trim();
      if (value) params.set(key, value);
    }
    try {
      const data = await request(`/api/admin/users/?${params}`);
      if (requestId !== usersRequestId) return;
      total = data.total_count;
      renderUsers(data.results);
      const saved = JSON.parse(sessionStorage.getItem('admin-list-position') || 'null');
      if (saved?.url === listUrl.href) {
        list.scrollTop = saved.top;
        if (!selectedId) window.scrollTo(0, saved.pageY);
      }
      const anchor = document.getElementById(location.hash.slice(1));
      if (anchor && list.contains(anchor)) anchor.focus({preventScroll: saved?.url === listUrl.href});
      document.getElementById('user-count').textContent = `${total}명`;
      document.getElementById('page-label').textContent = total ? `${requestedOffset + 1}–${Math.min(total, requestedOffset + limit)} / ${total}` : '0명';
      document.getElementById('prev-page').disabled = requestedOffset === 0;
      document.getElementById('next-page').disabled = requestedOffset + limit >= total;
    } catch (cause) {
      if (requestId !== usersRequestId) return;
      list.replaceChildren();
      showError(listError, cause);
    }
  }

  function renderHistory(data) {
    const history = document.getElementById('history-list');
    history.replaceChildren();
    if (!data.results.length) addText(history, 'p', '부여 이력이 없어요.', 'empty');
    for (const grant of data.results) {
      const row = document.createElement('div');
      row.className = 'history-row';
      const main = document.createElement('div');
      addText(main, 'strong', (grant.resource_kind === 'slots' ? '대화창 슬롯 ' + grant.quantity + '개' : '대화권 ' + grant.quantity + '회'));
      addText(main, 'small', `부여 ${formatTime(grant.created_at)}`);
      row.appendChild(main);
      addText(row, 'span', grant.revoked_at ? '회수 ' + formatTime(grant.revoked_at) : '지급됨');
      if (!grant.revoked_at) {
        const button = addText(row, 'button', '미사용분 회수');
        button.type = 'button';
        button.disabled = mutationInFlight;
        button.addEventListener('click', async () => {
          if (mutationInFlight || !window.confirm('이 지급의 미사용분을 회수할까요?')) return;
          const target = selectedId;
          setMutationBusy(true);
          try {
            await write('/api/admin/users/' + target + '/manual-entitlement/' + grant.id + '/', 'DELETE');
            await Promise.all([loadDetail(), loadUsers()]);
          } catch (cause) { showError(detailError, cause); }
          finally { setMutationBusy(false); }
        });
      }
      history.appendChild(row);
    }
    document.getElementById('history-page').textContent = data.total_count
      ? `${historyOffset + 1}–${Math.min(data.total_count, historyOffset + 20)} / ${data.total_count}` : '0건';
    document.getElementById('history-prev').disabled = historyOffset === 0;
    document.getElementById('history-next').disabled = historyOffset + 20 >= data.total_count;
  }

  async function loadHistory() {
    if (!selectedId) return;
    const requestId = ++historyRequestId;
    const userId = selectedId;
    const requestedOffset = historyOffset;
    const historyError = document.getElementById('history-error');
    const retry = document.getElementById('history-retry');
    clearError(historyError);
    retry.hidden = true;
    document.getElementById('history-list').textContent = '이력을 불러오는 중이에요.';
    document.getElementById('history-page').textContent = '';
    document.getElementById('history-prev').disabled = true;
    document.getElementById('history-next').disabled = true;
    try {
      const data = await request(`/api/admin/users/${encodeURIComponent(userId)}/manual-entitlement/history/?limit=20&offset=${requestedOffset}`);
      if (requestId === historyRequestId) renderHistory(data);
    } catch (cause) {
      if (requestId !== historyRequestId) return;
      document.getElementById('history-list').replaceChildren();
      showError(historyError, new Error('지급 이력을 불러오지 못했어요. ' + cause.message));
      retry.hidden = false;
    }
  }

  async function loadDetail() {
    if (!selectedId) return;
    const requestId = ++detailRequestId;
    const userId = selectedId;
    clearError(detailError);
    const placeholder = document.getElementById('detail-placeholder');
    const content = document.getElementById('detail-content');
    placeholder.textContent = '사용자를 불러오는 중이에요.';
    placeholder.hidden = false;
    content.hidden = true;
    try {
      const user = await request('/api/admin/users/' + encodeURIComponent(userId) + '/');
      if (requestId !== detailRequestId || selectedId !== userId) return;
      document.getElementById('detail-title').textContent = user.nickname || user.name || user.email || '게스트';
      document.getElementById('detail-email').textContent = user.email;
      document.getElementById('detail-id').textContent = '사용자 ID ' + user.id;
      document.getElementById('detail-joined').textContent = formatTime(user.created_at);
      document.getElementById('detail-last-message').textContent = user.last_user_message_at === null
        ? '대화 기록 없음' : user.last_user_message_at ? formatTime(user.last_user_message_at) : '정보 미제공';
      document.getElementById('purchases-link').href = '/admin/users/' + encodeURIComponent(user.id) + '/purchases' + location.search;
      document.getElementById('detail-admin').hidden = !user.is_admin;
      document.getElementById('grant-controls').hidden = user.is_guest || user.is_admin;
      document.getElementById('purchase-count').textContent = user.purchase_count + '건';
      const effective = user.effective;
      document.getElementById('used-turns').textContent = user.used_turns == null ? '정보 미제공' : user.used_turns + '회';
      document.getElementById('used-conversations').textContent = user.used_conversations == null ? '정보 미제공' : user.used_conversations + '개';
      document.getElementById('remaining-turns').textContent = effective.unlimited ? '무제한'
        : effective.remaining_turns == null ? '잔액 미제공' : effective.remaining_turns + '회';
      document.getElementById('slot-limit').textContent = effective.unlimited ? '무제한' : effective.slot_limit + '개';
      placeholder.hidden = true;
      content.hidden = false;
      await loadHistory();
    } catch (cause) {
      if (requestId === detailRequestId && selectedId === userId) {
        placeholder.textContent = '사용자를 불러오지 못했어요.';
        showError(detailError, cause);
      }
    }
  }

  for (const field of filters.querySelectorAll('select')) {
    field.addEventListener('change', () => filters.requestSubmit());
  }
  function changePage(nextOffset) {
    const url = new URL(listUrl);
    url.searchParams.set('page', String(1 + nextOffset / limit));
    location.assign(url);
  }
  document.getElementById('prev-page').addEventListener('click', () => changePage(Math.max(0, offset - limit)));
  document.getElementById('next-page').addEventListener('click', () => changePage(offset + limit));
  document.getElementById('history-retry').addEventListener('click', loadHistory);
  document.getElementById('history-prev').addEventListener('click', () => { historyOffset = Math.max(0, historyOffset - 20); loadHistory(); });
  document.getElementById('history-next').addEventListener('click', () => { historyOffset += 20; loadHistory(); });

  function setMutationBusy(busy) {
    mutationInFlight = busy;
    grantForm.querySelector('button[type=submit]').disabled = busy;

  }

  grantForm.addEventListener('submit', async (event) => {
    event.preventDefault();
    if (!selectedId || mutationInFlight) return;
    clearError(detailError);
    const quantity = Number(grantForm.elements.quantity.value);
    const resource = grantForm.elements.resource_kind.value;
    const key = selectedId + ':' + resource + ':' + quantity;
    if (!pendingGrant || pendingGrant.key !== key) pendingGrant = {key, id: crypto.randomUUID()};
    const requestId = pendingGrant.id;
    setMutationBusy(true);
    try {
      await write(`/api/admin/users/${selectedId}/manual-entitlement/`, 'PUT', {
        request_id: requestId, resource_kind: resource, quantity,
      });
      pendingGrant = null;
      await Promise.all([loadDetail(), loadUsers()]);
    } catch (cause) {
      showError(detailError, cause);
    } finally {
      setMutationBusy(false);
    }
  });

  initializeSession().then((state) => {
    if (!state.verified) { window.location.assign('/admin'); return; }
    loadUsers();
    if (selectedId) loadDetail();
  }).catch((cause) => showError(listError, cause));
}

if (page === 'purchases') {
  const params = new URLSearchParams(location.search);
  params.set('user', location.pathname.split('/')[3]);
  document.getElementById('purchase-back').href = '/admin/users?' + params;
}

if (['topics', 'snacks', 'purchases'].includes(page)) {
  const list = document.getElementById('catalog-list');
  const error = document.getElementById('catalog-error');
  const filters = document.getElementById('catalog-filters');
  const previous = document.getElementById('catalog-prev');
  const next = document.getElementById('catalog-next');
  const label = document.getElementById('catalog-page');
  const limit = 20;
  let offset = 0;
  let requestId = 0;

  function line(parent, tag, value, className) {
    const node = document.createElement(tag);
    node.textContent = value ?? '';
    if (className) node.className = className;
    parent.appendChild(node);
    return node;
  }

  let fieldNumber = 0;
  function editField(parent, title, value, options = {}) {
    const label = line(parent, 'label', title);
    const field = document.createElement(options.multiline ? 'textarea' : 'input');
    field.value = value ?? '';
    field.required = !options.optional;
    if (options.min) field.minLength = options.min;
    if (options.max) field.maxLength = options.max;
    if (options.multiline) field.rows = 2;
    label.append(field);
    const feedback = line(parent, 'small', '', 'error');
    feedback.id = 'field-error-' + ++fieldNumber;
    feedback.hidden = true;
    field.setAttribute('aria-describedby', feedback.id);
    field.addEventListener('invalid', () => {
      feedback.textContent = field.validationMessage;
      feedback.hidden = false;
      field.setAttribute('aria-invalid', 'true');
    });
    field.addEventListener('input', () => {
      feedback.hidden = true;
      field.removeAttribute('aria-invalid');
    });
    return field;
  }

  function boundField(parent, object, key, title, options) {
    const field = editField(parent, title, object[key], options);
    field.addEventListener('input', () => {
      if (!field.required && !field.value.trim()) delete object[key];
      else object[key] = field.value;
    });
    return field;
  }

  function topicFields(form, card) {
    boundField(form, card, 'summary', '준비 카드 요약', {min: 8, max: 1000, multiline: true});
    for (const direction of card.directions) {
      const group = line(form, 'fieldset', '');
      const names = {CASUAL_CHAT: '자유 대화', DEBATE: '토론', EXPLANATION_PRACTICE: '설명 연습'};
      line(group, 'legend', names[direction.direction] || direction.direction);
      boundField(group, direction, 'title', '방향 제목', {min: 2, max: 100});
      boundField(group, direction, 'description', '방향 설명', {min: 2, max: 300, multiline: true});
      for (const [index] of direction.first_questions.entries()) {
        const question = boundField(group, direction.first_questions, index, '질문 ' + (index + 1), {min: 8, max: 180});
        question.pattern = '.*[?？]';
        question.title = '물음표로 끝나는 질문을 입력해 주세요.';
        boundField(group, direction.first_question_translations, index, '질문 ' + (index + 1) + ' 번역', {min: 2, max: 300});
      }
    }
  }

  function snackFields(form, payload) {
    const labels = {meaning: '뜻', label: '구분', situation: '상황', usage: '쓰임',
      literal_meaning: '직역', example: '예문', example_translation: '예문 번역'};
    function addFields(parent, entry) {
      for (const [key, title] of Object.entries(labels)) {
        if (!(key in entry) && !(key === 'example_translation' && 'example' in entry)) continue;
        const example = key.startsWith('example');
        boundField(parent, entry, key, title, {max: example ? 240 : key === 'label' ? 48 : 160,
          optional: key === 'example_translation', multiline: example});
      }
    }
    if (payload.headword || payload.expression) line(form, 'strong', payload.headword || payload.expression);
    addFields(form, payload);
    for (const entry of payload.items || []) {
      const group = line(form, 'fieldset', '');
      line(group, 'legend', entry.expression);
      addFields(group, entry);
    }
  }

  function addEditActions(row, item) {
    const editable = page === 'topics' ? !item.archived_at
      : ['published', 'draft'].includes(item.status) && !!item.payload;
    if (!editable) return;
    const actions = line(row, 'div', '', 'catalog-actions');
    const edit = line(actions, 'button', '수정', 'text-button');
    edit.type = 'button';
    const archive = line(actions, 'button', '보관', 'text-button danger-text');
    archive.type = 'button';
    const endpoint = `/api/admin/catalog/${page}/${encodeURIComponent(item.id)}/`;
    edit.addEventListener('click', () => {
      if (row.querySelector('.catalog-edit')) return;
      edit.disabled = true;
      const form = line(row, 'form', '', 'catalog-edit');
      const main = editField(form, page === 'topics' ? '주제 문구' : '지식 요약',
        page === 'topics' ? item.text : item.knowledge_summary, page === 'topics' ? {min: 8, max: 90} : {max: 240});
      const legacyQuestion = page === 'topics' && !item.prep_card
        ? editField(form, '첫 질문', item.first_question) : null;
      if (page === 'topics' && item.prep_card) {
        line(form, 'p', '주제 문구를 바꾸면 준비 카드도 함께 수정해 주세요. 첫 질문은 카드에서 자동으로 정해져요.', 'muted');
      }
      if (page === 'snacks') line(form, 'p', '지식 식별자와 표현은 유지해요. 본문의 설명·예문을 수정할 수 있어요.', 'muted');
      const prepared = structuredClone(page === 'topics' ? item.prep_card : item.payload);
      if (page === 'snacks') snackFields(form, prepared);
      else if (prepared) topicFields(form, prepared);
      const formError = line(form, 'p', '', 'error');
      formError.setAttribute('role', 'alert');
      formError.hidden = true;
      main.focus();
      const save = line(form, 'button', '저장', 'button button-primary');
      save.type = 'submit';
      const cancel = line(form, 'button', '취소', 'text-button');
      cancel.type = 'button';
      cancel.addEventListener('click', () => { form.remove(); edit.disabled = false; edit.focus(); });
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        clearError(formError);
        const body = page === 'topics'
          ? {expected_version: item.version, text: main.value,
             first_question: legacyQuestion?.value ?? null, prep_card: prepared}
          : {expected_version: item.version, knowledge_summary: main.value, payload: prepared};
        save.disabled = true;
        cancel.disabled = true;
        try { await write(endpoint, 'PATCH', body); await loadCatalog(); }
        catch (cause) {
          const message = {invalid_prepared_card: '요약 길이와 모국어 표기를 확인해 주세요.',
            invalid_prepared_directions: '방향 설명과 질문의 언어, 질문 중복 및 번역을 확인해 주세요.'}[cause.message];
          showError(formError, message ? new Error(message) : cause);
          save.disabled = false;
          cancel.disabled = false;
        }
      });
    });
    archive.addEventListener('click', async () => {
      if (!window.confirm('이 항목을 보관해 앱 목록에서 제외할까요?')) return;
      clearError(error);
      archive.disabled = true;
      try { await write(endpoint, 'DELETE', {expected_version: item.version}); await loadCatalog(); }
      catch (cause) { showError(error, cause); archive.disabled = false; }
    });
  }

  function addTopicDetail(row, item) {
    const button = line(row, 'button', '상세 보기', 'text-button catalog-detail-button');
    button.type = 'button';
    button.setAttribute('aria-expanded', 'false');
    const detail = line(row, 'section', '', 'topic-detail');
    detail.hidden = true;
    const card = item.prep_card;
    if (!card?.directions?.length) {
      line(detail, 'p', '저장된 대화 방향이 없어요. 첫 질문만 사용해요.', 'muted');
    } else {
      if (card.summary) line(detail, 'p', card.summary, 'topic-summary');
      for (const direction of card.directions) {
        const group = line(detail, 'div', '', 'topic-direction');
        line(group, 'h3', direction.title || direction.direction);
        if (direction.description) line(group, 'p', direction.description, 'muted');
        const questions = line(group, 'ol', '', 'topic-questions');
        for (const [index, question] of (direction.first_questions || []).entries()) {
          const entry = line(questions, 'li', question);
          const translation = direction.first_question_translations?.[index];
          if (translation) line(entry, 'small', translation);
        }
      }
    }
    button.addEventListener('click', () => {
      detail.hidden = !detail.hidden;
      button.textContent = detail.hidden ? '상세 보기' : '상세 닫기';
      button.setAttribute('aria-expanded', String(!detail.hidden));
    });
  }

  function snackTypeLabel(type, korean) {
    const labels = {
      regional_variant: ['지역마다 다른 표현', 'Regional expressions'],
      usage_contrast: ['비슷하지만 다른 쓰임', 'Usage differences'],
      homonym: ['같은 소리, 다른 뜻', 'Same sound, different meanings'],
      register_contrast: ['상황에 맞는 말투', 'The right tone'],
      collocation: ['함께 쓰면 자연스러운 말', 'Words that go together'],
      idiomatic_expression: ['표현 속 숨은 뜻', 'Beyond literal meaning'],
    };
    return (labels[type] || [type, type])[korean ? 0 : 1];
  }

  function registerLabel(label, korean) {
    if (!korean) return label;
    return {formal: '격식 있는 표현', informal: '일상적인 표현',
      polite: '정중한 표현', casual: '편한 표현'}[label.toLowerCase()] || label;
  }

  function exampleText(parent, example, expression) {
    const source = example.toLocaleLowerCase();
    const needle = expression.toLocaleLowerCase();
    const word = /[\p{L}\p{N}]/u;
    let position = 0;
    let searchFrom = 0;
    while (needle && searchFrom < example.length) {
      const found = source.indexOf(needle, searchFrom);
      if (found < 0) break;
      const end = found + expression.length;
      if ((found > 0 && word.test(example[found - 1]) && word.test(expression[0])) ||
          (end < example.length && word.test(example[end]) && word.test(expression[expression.length - 1]))) {
        searchFrom = end;
        continue;
      }
      parent.appendChild(document.createTextNode(example.slice(position, found)));
      line(parent, 'strong', example.slice(found, end));
      position = end;
      searchFrom = end;
    }
    parent.appendChild(document.createTextNode(example.slice(position)));
  }

  function addSnackPreview(row, item) {
    if (!item.payload) return;
    const korean = item.explanation_language === 'ko';
    const payload = item.payload;
    const preview = line(row, 'section', '', `snack-preview snack-${item.content_type}`);
    line(preview, 'h3', snackTypeLabel(item.content_type, korean), 'snack-preview-title');
    if (item.content_type === 'regional_variant' && payload.meaning) {
      line(preview, 'p', payload.meaning, 'snack-top-meaning');
    }
    const items = item.content_type === 'idiomatic_expression' ? [payload]
      : Array.isArray(payload.items) ? payload.items : [];
    const cores = line(preview, 'div', '', `snack-cores${items.length === 2 ? ' two' : ''}`);
    for (const entry of items) {
      const core = line(cores, 'div', '', 'snack-core');
      if (entry.label) line(core, 'span', item.content_type === 'register_contrast'
        ? registerLabel(entry.label, korean) : entry.label, 'snack-core-label');
      line(core, 'strong', entry.expression, 'snack-expression');
      if (entry.meaning || entry.usage) line(core, 'p', entry.meaning || entry.usage, 'snack-core-detail');
    }
    const examples = items.filter(entry => entry.example);
    if (examples.length) {
      line(preview, 'h4', korean ? '이렇게 써요' : 'In conversation', 'snack-section-title');
      for (const entry of examples) {
        const block = line(preview, 'div', '', 'snack-example');
        const example = line(block, 'p', '');
        exampleText(example, entry.example, entry.expression || '');
        if (entry.example_translation) line(block, 'p', entry.example_translation, 'snack-translation');
      }
    }
    if (item.content_type === 'idiomatic_expression' && payload.usage) {
      line(preview, 'h4', korean ? '언제 쓰나요?' : 'When to use it', 'snack-section-title snack-usage-title');
      line(preview, 'p', payload.usage, 'snack-usage');
    }
  }

  function rowFor(item) {
    const row = document.createElement('article');
    row.className = 'catalog-row';
    if (page === 'topics') {
      line(row, 'strong', item.text);
      line(row, 'small', `${item.native_language} → ${item.target_language} · 발행 ${formatTime(item.published_at)}`);
      line(row, 'small', item.archived_at ? `보관 ${formatTime(item.archived_at)}` : item.app_visible ? '앱 노출 가능' : '앱 노출 제외 · 첫 질문 없음');
      line(row, 'small', `첫 질문: ${item.first_question || '없음'}`);
      addTopicDetail(row, item);
    } else if (page === 'snacks') {
      row.classList.add('snack-row');
      line(row, 'strong', item.knowledge_summary);
      const optionText = (name, value) => Array.from(filters.elements[name].options).find(option => option.value === value)?.text || value;
      line(row, 'small', `${optionText('content_language', item.content_language)} · ${optionText('content_type', item.content_type)} · ${optionText('status', item.status)} · 생성 ${formatTime(item.created_at)}`);
      if (item.published_at) line(row, 'small', `발행 ${formatTime(item.published_at)}`);
      addSnackPreview(row, item);
    } else {
      line(row, 'strong', `${item.resource_kind === 'slots' ? '대화창 슬롯' : '대화권'} ${item.quantity}${item.resource_kind === 'slots' ? '개' : '회'} · ${item.status}`);
      line(row, 'small', `${item.provider} · ${item.product_id} · ${({Production: '운영', Sandbox: '테스트'})[item.environment] || item.environment} · 서버 기록 ${formatTime(item.created_at)}`);
      line(row, 'small', `거래 ID ${item.transaction_id}`);
      line(row, 'small', `첫 사용 ${item.first_used_at ? formatTime(item.first_used_at) : '없음'} · 지원 환불 검토 ${item.support_refund_eligible ? '가능' : '불가'}`);
    }
    if (page !== 'purchases') addEditActions(row, item);
    return row;
  }

  async function loadCatalog() {
    const currentRequest = ++requestId;
    const currentOffset = offset;
    clearError(error);
    list.replaceChildren();
    line(list, 'p', '목록을 불러오는 중이에요.', 'empty');
    previous.disabled = true;
    next.disabled = true;
    const params = new URLSearchParams({limit: String(limit), offset: String(currentOffset)});
    if (filters) for (const field of filters.elements) {
      if (!field.value) continue;
      if (field.name === 'language_pair') {
        const [native, target] = field.value.split('-');
        params.set('native_language', native);
        params.set('target_language', target);
      } else params.set(field.name, field.value);
    }
    const userId = page === 'purchases' ? window.location.pathname.split('/')[3] : null;
    const endpoint = page === 'purchases' ? `/api/admin/users/${encodeURIComponent(userId)}/purchases/`
      : `/api/admin/catalog/${page}/`;
    try {
      const data = await request(`${endpoint}?${params}`);
      if (currentRequest !== requestId) return;
      if (currentOffset > 0 && currentOffset >= data.total_count) {
        offset = Math.max(0, currentOffset - limit);
        loadCatalog();
        return;
      }
      list.replaceChildren();
      if (!data.results.length) line(list, 'p', '표시할 항목이 없어요.', 'empty');
      for (const item of data.results) list.appendChild(rowFor(item));
      if (page === 'purchases') {
        document.getElementById('purchase-total').textContent = `전체 거래 ${data.total_count}건 · 테스트 포함`;
        document.getElementById('purchase-user').textContent = `사용자 ID ${data.user_id}`;
        const effective = data.effective;
        document.getElementById('purchase-balance').textContent = effective.unlimited ? '무제한 계정'
          : `현재 대화창 슬롯 ${effective.slot_limit}개 · 대화권 ${effective.remaining_turns == null ? '잔액 미제공' : effective.remaining_turns + '회'}`;
      }
      const total = data.total_count;
      label.textContent = total ? `${currentOffset + 1}–${Math.min(currentOffset + limit, total)} / ${total}` : '0건';
      previous.disabled = currentOffset === 0;
      next.disabled = currentOffset + limit >= total;
    } catch (cause) {
      if (currentRequest !== requestId) return;
      list.replaceChildren();
      showError(error, cause);
    }
  }

  filters?.addEventListener('change', () => { offset = 0; loadCatalog(); });
  previous.addEventListener('click', () => { offset = Math.max(0, offset - limit); loadCatalog(); });
  next.addEventListener('click', () => { offset += limit; loadCatalog(); });
  initializeSession().then(loadCatalog).catch((cause) => showError(error, cause));
}

if (page === 'analytics') {
  const form = document.getElementById('analytics-filters');
  const results = document.getElementById('analytics-results');
  const status = document.getElementById('analytics-status');
  let latestRequest = 0;

  const chart = document.getElementById('signup-chart');
  const tooltip = document.getElementById('signup-tooltip');
  let activeDay = null;

  function hideTooltip() {
    tooltip.hidden = true;
    chart.removeAttribute('aria-describedby');
    activeDay = null;
  }

  function showTooltip(column) {
    activeDay = column;
    tooltip.textContent = column.getAttribute('aria-label');
    tooltip.hidden = false;
    chart.setAttribute('aria-describedby', tooltip.id);
    const bounds = chart.getBoundingClientRect();
    const day = column.getBoundingClientRect();
    const center = day.left - bounds.left + day.width / 2;
    tooltip.style.left = Math.max(0, Math.min(center - tooltip.offsetWidth / 2, bounds.width - tooltip.offsetWidth)) + 'px';
  }

  chart.addEventListener('pointerover', event => {
    const column = event.target.closest('.chart-day');
    if (column) showTooltip(column);
  });
  chart.addEventListener('click', event => {
    const column = event.target.closest('.chart-day');
    if (column) showTooltip(column);
  });
  chart.addEventListener('pointerleave', hideTooltip);
  chart.addEventListener('blur', hideTooltip);
  chart.addEventListener('scroll', () => {
    if (!activeDay) return;
    const bounds = chart.getBoundingClientRect();
    const day = activeDay.getBoundingClientRect();
    if (day.right <= bounds.left || day.left >= bounds.right) hideTooltip();
    else showTooltip(activeDay);
  });
  chart.addEventListener('keydown', event => {
    if (event.key === 'Escape') hideTooltip();
    if (!['ArrowLeft', 'ArrowRight'].includes(event.key) || !chart.firstElementChild) return;
    event.preventDefault();
    const column = activeDay
      ? (event.key === 'ArrowRight' ? activeDay.nextElementSibling : activeDay.previousElementSibling) || activeDay
      : chart.firstElementChild;
    column.scrollIntoView({block: 'nearest', inline: 'nearest'});
    showTooltip(column);
  });

  async function loadAnalytics() {
    const requestId = ++latestRequest;
    hideTooltip();
    results.hidden = true;
    status.textContent = '집계 중이에요.';
    const params = new URLSearchParams();
    for (const [name, value] of new FormData(form)) {
      if (value) params.set(name, value);
    }
    try {
      const data = await request('/api/admin/users/analytics/?' + params);
      if (requestId !== latestRequest) return;
      document.getElementById('total-members').textContent = data.total_members.toLocaleString('ko-KR') + '명';
      document.getElementById('new-members').textContent = data.new_members_7d.toLocaleString('ko-KR') + '명';
      document.getElementById('active-chat-members').textContent = data.active_chat_members_7d.toLocaleString('ko-KR') + '명';
      form.elements.start.value = data.start;
      form.elements.end.value = data.end;
      for (const key of ['signups', 'conversation', 'purchase']) {
        const card = document.getElementById('metric-' + key);
        const value = card.querySelector('strong');
        const detail = card.querySelector('small');
        if (key === 'signups') {
          card.href = '/admin/users?' + new URLSearchParams({ start: data.start, end: data.end, is_admin: 'false', is_guest: 'false' });
          const delta = data.signups - data.previous;
          value.textContent = data.signups + '명';
          detail.textContent = '직전 동일 기간 대비 ' + (delta > 0 ? '+' : '') + delta + '명';
        } else {
          value.textContent = data.eligible ? (100 * data[key] / data.eligible).toFixed(1) + '%' : '집계 대기';
          detail.textContent = data[key] + '명 / ' + data.eligible + '명';
        }
      }
      const peak = data.daily.reduce((max, day) => Math.max(max, day.count), 0);
      const bars = document.createDocumentFragment();
      for (const [index, day] of data.daily.entries()) {
        const column = document.createElement('div');
        column.className = 'chart-day';
        column.setAttribute('aria-label', day.date + ' · 가입자 ' + day.count + '명');
        const bar = document.createElement('i');
        bar.style.height = (peak ? 100 * day.count / peak : 0) + '%';
        column.setAttribute('role', 'img');
        const plot = document.createElement('div');
        plot.className = 'chart-plot';
        plot.append(bar);
        column.append(plot);
        if (index % 15 === 0) {
          const date = document.createElement('time');
          date.dateTime = day.date;
          date.textContent = day.date.slice(5).replace('-', '/');
          column.append(date);
        }
        bars.append(column);
      }
      document.getElementById('signup-chart').replaceChildren(bars);
      document.getElementById('chart-scale').textContent = '일 최대 ' + peak + '명';
      status.textContent = '';
      results.hidden = false;
    } catch (error) {
      if (requestId === latestRequest) status.textContent = error.message;
    }
  }
  form.addEventListener('submit', event => { event.preventDefault(); loadAnalytics(); });
  loadAnalytics();
}

if (page === 'dashboard') {
  const byId = id => document.getElementById(id);
  const dialog = byId('chat-dialog');
  const browser = byId('chat-browser');
  const error = byId('chat-error');
  const list = byId('chat-list');
  const messages = byId('chat-messages');
  const moreChats = byId('more-chats');
  const moreMessages = byId('more-messages');
  const title = byId('thread-title');
  const userId = new URLSearchParams(location.search).get('user');
  const path = '/api/admin/users/' + encodeURIComponent(userId) + '/chats/';
  let chatId = '', listVersion = 0, threadVersion = 0;
  let chatOffset = 0, messageOffset = 0, selectedButton;
  function append(parent, tag, value) {
    const node = document.createElement(tag);
    node.textContent = value;
    parent.append(node);
    return node;
  }
  function getPage(url, offset) {
    return request(url + '?offset=' + offset);
  }
  async function loadMessages() {
    const version = ++threadVersion;
    moreMessages.disabled = true;
    clearError(error);
    try {
      const data = await getPage(path + encodeURIComponent(chatId) + '/', messageOffset);
      if (version !== threadVersion || !dialog.open) return;
      if (!messageOffset) {
        messages.replaceChildren();
        if (!data.has_user_message) append(messages, 'p', '아직 사용자 메시지가 없어요.');
      }
      for (const item of data.results) {
        const row = append(messages, 'article', '');
        row.className = 'chat-message ' + item.role;
        append(row, 'strong', (item.role === 'user' ? '사용자' : 'AI') + ' · ' + formatTime(item.created_at));
        append(row, 'p', item.content);
      }
      messageOffset += data.results.length;
      moreMessages.hidden = !data.has_more;
      moreMessages.textContent = '메시지 더 보기';
    } catch (cause) {
      if (version !== threadVersion || !dialog.open) return;
      showError(error, cause);
      moreMessages.textContent = '메시지 다시 시도';
      moreMessages.hidden = false;
    } finally {
      if (version === threadVersion) moreMessages.disabled = false;
    }
  }
  function selectChat(item, button) {
    selectedButton?.removeAttribute('aria-current');
    selectedButton = button;
    button.setAttribute('aria-current', 'true');
    chatId = item.id;
    messageOffset = 0;
    browser.classList.add('thread-open');
    title.textContent = item.title || '제목 없는 대화';
    byId('thread-id').textContent = chatId;
    byId('thread-meta').hidden = false;
    title.focus();
    messages.textContent = '메시지를 불러오는 중이에요.';
    moreMessages.hidden = true;
    loadMessages();
  }
  async function loadChats() {
    const version = ++listVersion;
    moreChats.disabled = true;
    if (!chatOffset) list.textContent = '대화를 불러오는 중이에요.';
    clearError(error);
    try {
      const data = await getPage(path, chatOffset);
      if (version !== listVersion || !dialog.open) return;
      if (!chatOffset) list.replaceChildren();
      moreChats.textContent = '대화 더 보기';
      for (const item of data.results) {
        const button = append(list, 'button', '');
        button.className = 'chat-choice';
        append(button, 'strong', item.title || '제목 없는 대화');
        append(button, 'small', item.last_message_at ? formatTime(item.last_message_at) : '메시지 없음');
        button.addEventListener('click', () => selectChat(item, button));
      }
      if (!chatOffset && !data.results.length) list.textContent = '채팅 내역이 없어요.';
      if (!chatOffset) list.querySelector('button')?.focus();
      chatOffset += data.results.length;
      moreChats.hidden = !data.has_more;
    } catch (cause) {
      if (version !== listVersion || !dialog.open) return;
      if (!chatOffset) list.replaceChildren();
      showError(error, cause);
      moreChats.textContent = '대화 다시 시도';
      moreChats.hidden = false;
    } finally {
      if (version === listVersion) moreChats.disabled = false;
    }
  }
  byId('open-chats').addEventListener('click', () => {
    byId('chat-title').textContent = byId('detail-title').textContent + ' · 채팅 내역';
    dialog.showModal();
    browser.hidden = false;
    moreChats.hidden = moreMessages.hidden = true;
    loadChats();
  });
  byId('close-chats').addEventListener('click', () => dialog.close());
  dialog.addEventListener('close', () => {
    ++listVersion;
    ++threadVersion;
    chatId = '';
    selectedButton = null;
    list.replaceChildren();
    messages.replaceChildren();
    title.textContent = '대화를 선택해 주세요';
    byId('thread-meta').hidden = true;
    byId('thread-id').textContent = '';
    chatOffset = messageOffset = 0;
    clearError(error);
    browser.hidden = true;
    browser.classList.remove('thread-open');
  });
  moreChats.addEventListener('click', loadChats);
  moreMessages.addEventListener('click', loadMessages);
  byId('back-to-chats').addEventListener('click', () => {
    browser.classList.remove('thread-open');
    selectedButton?.focus();
  });
}
