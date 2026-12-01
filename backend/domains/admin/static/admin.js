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

function formatTime(value) {
  if (!value) return '기한 없음';
  const normalized = /(?:Z|[+-]\d\d:\d\d)$/.test(value) ? value : `${value}Z`;
  const date = new Date(normalized);
  return Number.isNaN(date.getTime()) ? '시각 확인 필요' : new Intl.DateTimeFormat('ko-KR', {
    year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit',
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
      window.location.assign('/admin');
    } catch (cause) {
      showError(error, cause);
    } finally {
      button.disabled = false;
    }
  });
}

if (page === 'dashboard') {
  const filters = document.getElementById('filters');
  const list = document.getElementById('user-list');
  const listError = document.getElementById('list-error');
  const detailError = document.getElementById('detail-error');
  const grantForm = document.getElementById('grant-form');
  let offset = 0;
  let total = 0;
  let selectedId = null;
  let historyOffset = 0;
  let usersRequestId = 0;
  let detailRequestId = 0;
  let historyRequestId = 0;
  let mutationInFlight = false;
  let pendingGrant = null;
  const limit = 20;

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
      const row = document.createElement('button');
      row.type = 'button';
      row.className = `user-row${selectedId === user.id ? ' selected' : ''}`;
      const person = document.createElement('span');
      addText(person, 'strong', user.nickname || user.name || user.email);
      addText(person, 'small', user.email);
      row.appendChild(person);
      addText(row, 'span', user.is_admin ? 'ADMIN' : planName(user.effective.plan),
        `plan-pill${user.is_admin ? ' admin' : ''}`);
      row.addEventListener('click', () => {
        selectedId = user.id;
        historyOffset = 0;
        for (const item of list.querySelectorAll('.user-row')) item.classList.remove('selected');
        row.classList.add('selected');
        loadDetail();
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
    const params = new URLSearchParams({ limit: String(limit), offset: String(requestedOffset) });
    for (const key of ['q', 'is_admin']) {
      const value = filters.elements[key].value.trim();
      if (value) params.set(key, value);
    }
    try {
      const data = await request(`/api/admin/users/?${params}`);
      if (requestId !== usersRequestId) return;
      total = data.total_count;
      renderUsers(data.results);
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

  function renderEntitlement(data) {
    document.getElementById('effective-plan').textContent = data.effective.unlimited ? '무제한' : '대화창 슬롯 ' + data.effective.slot_limit + '개';
    document.getElementById('effective-detail').textContent = '대화권 ' + (data.effective.remaining_turns ?? '∞') + '회';
    document.getElementById('apple-plan').textContent = data.purchases.length + '건';
    document.getElementById('apple-detail').textContent = data.purchases.map(p => p.transaction_id + ' · ' + p.product_id + ' · ' + p.status + ' · 지원 환불 검토 ' + (p.support_refund_eligible ? '가능' : '불가')).join('\n');
    document.getElementById('manual-plan').textContent = '체험 대화권 ' + (data.effective.trial_turns ?? 0) + '회';
    document.getElementById('manual-detail').textContent = '구매·수동 대화권 ' + (data.effective.paid_turns ?? 0) + '회';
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
    const data = await request(`/api/admin/users/${userId}/manual-entitlement/history/?limit=20&offset=${requestedOffset}`);
    if (requestId === historyRequestId && selectedId === userId && historyOffset === requestedOffset) renderHistory(data);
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
      const [user, entitlement] = await Promise.all([
        request(`/api/admin/users/${userId}/`),
        request(`/api/admin/users/${userId}/entitlement/`),
      ]);
      if (requestId !== detailRequestId || selectedId !== userId) return;
      document.getElementById('detail-title').textContent = user.nickname || user.name || user.email;
      document.getElementById('detail-email').textContent = user.email;
      document.getElementById('detail-id').textContent = user.id;
      document.getElementById('purchases-link').href = `/admin/users/${encodeURIComponent(user.id)}/purchases`;
      document.getElementById('detail-admin').hidden = !user.is_admin;
      renderEntitlement(entitlement);
      await loadHistory();
      if (requestId !== detailRequestId || selectedId !== userId) return;
      placeholder.hidden = true;
      content.hidden = false;
    } catch (cause) {
      if (requestId === detailRequestId && selectedId === userId) {
        placeholder.textContent = '사용자를 불러오지 못했어요.';
        showError(detailError, cause);
      }
    }
  }

  filters.addEventListener('submit', (event) => { event.preventDefault(); offset = 0; loadUsers(); });
  for (const field of filters.querySelectorAll('select')) {
    field.addEventListener('change', () => { offset = 0; loadUsers(); });
  }
  document.getElementById('prev-page').addEventListener('click', () => { offset = Math.max(0, offset - limit); loadUsers(); });
  document.getElementById('next-page').addEventListener('click', () => { offset += limit; loadUsers(); });
  document.getElementById('history-prev').addEventListener('click', () => { historyOffset = Math.max(0, historyOffset - 20); loadHistory().catch((cause) => showError(detailError, cause)); });
  document.getElementById('history-next').addEventListener('click', () => { historyOffset += 20; loadHistory().catch((cause) => showError(detailError, cause)); });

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
  }).catch((cause) => showError(listError, cause));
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

  function editField(form, title, value, multiline = false) {
    const label = line(form, 'label', title);
    const field = document.createElement(multiline ? 'textarea' : 'input');
    field.value = value ?? '';
    field.required = true;
    if (multiline) field.rows = 10;
    label.appendChild(field);
    return field;
  }

  function addEditActions(row, item) {
    const editable = page === 'topics' ? !item.archived_at
      : ['published', 'draft'].includes(item.status) && !!item.payload;
    if (!editable) return;
    const actions = line(row, 'div', '', 'catalog-actions');
    const edit = line(actions, 'button', '수정', 'text-button');
    edit.type = 'button';
    const archive = line(actions, 'button', '삭제(보관)', 'text-button danger-text');
    archive.type = 'button';
    const endpoint = `/api/admin/catalog/${page}/${encodeURIComponent(item.id)}/`;
    edit.addEventListener('click', () => {
      if (row.querySelector('.catalog-edit')) return;
      edit.disabled = true;
      const form = line(row, 'form', '', 'catalog-edit');
      const main = editField(form, page === 'topics' ? '주제 문구' : '지식 요약',
        page === 'topics' ? item.text : item.knowledge_summary);
      const legacyQuestion = page === 'topics' && !item.prep_card
        ? editField(form, '첫 질문', item.first_question) : null;
      if (page === 'topics' && item.prep_card) {
        line(form, 'p', '주제 문구를 바꾸면 준비 카드도 함께 수정해 주세요. 첫 질문은 카드에서 자동으로 정해져요.', 'muted');
      }
      if (page === 'snacks') line(form, 'p', '지식 식별자와 표현은 유지해요. 본문의 설명·예문을 수정할 수 있어요.', 'muted');
      const jsonField = page === 'topics' && item.prep_card
        ? editField(form, '준비 카드 JSON', JSON.stringify(item.prep_card, null, 2), true)
        : page === 'snacks' ? editField(form, '본문 JSON', JSON.stringify(item.payload, null, 2), true) : null;
      const save = line(form, 'button', '저장', 'button button-primary');
      save.type = 'submit';
      const cancel = line(form, 'button', '취소', 'text-button');
      cancel.type = 'button';
      cancel.addEventListener('click', () => { form.remove(); edit.disabled = false; });
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        clearError(error);
        let parsed = null;
        try { if (jsonField) parsed = JSON.parse(jsonField.value); }
        catch { showError(error, new Error('JSON 형식을 확인해 주세요.')); return; }
        const body = page === 'topics'
          ? {expected_version: item.version, text: main.value,
             first_question: legacyQuestion?.value ?? null, prep_card: item.prep_card ? parsed : null}
          : {expected_version: item.version, knowledge_summary: main.value, payload: parsed};
        save.disabled = true;
        cancel.disabled = true;
        try { await write(endpoint, 'PATCH', body); await loadCatalog(); }
        catch (cause) { showError(error, cause); save.disabled = false; cancel.disabled = false; }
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
      line(row, 'small', `${item.content_language} · ${item.content_type} · ${item.status} · 생성 ${formatTime(item.created_at)}`);
      if (item.published_at) line(row, 'small', `발행 ${formatTime(item.published_at)}`);
      addSnackPreview(row, item);
    } else {
      line(row, 'strong', `${item.resource_kind === 'slots' ? '대화창 슬롯' : '대화권'} ${item.quantity}${item.resource_kind === 'slots' ? '개' : '회'} · ${item.status}`);
      line(row, 'small', `${item.product_id} · ${item.environment} · 구매 ${formatTime(item.created_at)}`);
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
        document.getElementById('purchase-user').textContent = `사용자 ID ${data.user_id}`;
        const effective = data.effective;
        document.getElementById('purchase-balance').textContent = effective.unlimited ? '무제한 계정'
          : `현재 대화창 슬롯 ${effective.slot_limit}개 · 대화권 ${effective.remaining_turns}회`;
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
