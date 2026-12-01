from datetime import date, datetime, timedelta
from types import SimpleNamespace
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

from database import Base, get_db
from domains.admin.router import access_router, catalog_router, router as users_router
from domains.admin.web import router as web_router
from domains.auth.models import ProfileModel
from domains.conversation.models import WeeklyTopicBatchModel, WeeklyTopicModel
from domains.conversation.topic_repository import WeeklyTopicRepository
from domains.language_snacks.models import LanguageSnackModel
from domains.language_snacks.repository import LanguageSnackRepository
from domains.admin.catalog import update_topic
from shared.billing_models import PurchaseDeliveryModel


def test_admin_lists_require_session_and_paginate_all_weeks(monkeypatch):
    monkeypatch.setattr('domains.admin.access.get_settings', lambda: SimpleNamespace(
        admin_access_code='test-shared-admin-code', is_dev=True))
    engine = create_engine('sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool)
    Base.metadata.create_all(engine)
    db = sessionmaker(bind=engine)()
    user_id = str(uuid4())
    db.add(ProfileModel(id=user_id, email='learner@example.com', name='Learner'))
    for index, week in enumerate((date(2026, 9, 28), date(2026, 10, 5))):
        batch = WeeklyTopicBatchModel(id=str(uuid4()), native_language='ko', target_language='en',
                                      week_start=week, published_at=datetime(2026, 10, 5) + timedelta(days=index))
        db.add(batch)
        db.add(WeeklyTopicModel(id=str(uuid4()), batch=batch, text=f'주제 {index}',
                                first_question='Hello?' if index else None, position=0))
    snack_id = str(uuid4())
    identity = {'relation': 'regional_equivalent', 'entries': [
        {'language': 'en', 'expression': 'crisps', 'sense': 'potato_snack', 'variety': 'GB'},
        {'language': 'en', 'expression': 'chips', 'sense': 'potato_snack', 'variety': 'US'},
    ]}
    snack_payload = {'meaning': '감자 과자', 'items': [
        {'label': '영국', 'expression': 'crisps'}, {'label': '미국', 'expression': 'chips'},
    ]}
    db.add(LanguageSnackModel(id=snack_id, content_type='regional_variant', content_language='en',
                              explanation_language='ko', identity=identity, knowledge_key='a' * 64,
                              knowledge_summary='첫 스낵', status='published', origin='manual', payload=snack_payload,
                              published_at=datetime.utcnow()))
    db.add(LanguageSnackModel(id=str(uuid4()), content_type='homonym', content_language='ko',
                              explanation_language='en', identity={}, knowledge_key='b' * 64,
                              knowledge_summary='둘째 스낵', status='reserved', origin='manual'))
    for index in range(3):
        db.add(PurchaseDeliveryModel(transaction_id=f'tx-{index}', user_id=user_id,
                                     product_id='test-product', environment='Sandbox',
                                     resource_kind='slots', quantity=1, status='granted',
                                     created_at=datetime(2026, 10, index + 1)))
    db.commit()
    app = FastAPI()
    for router in (users_router, catalog_router, access_router, web_router):
        app.include_router(router)
    app.dependency_overrides[get_db] = lambda: db
    client = TestClient(app)

    paths = ['/api/admin/catalog/topics/', '/api/admin/catalog/snacks/',
             f'/api/admin/users/{user_id}/purchases/']
    for path in paths:
        assert client.get(path).status_code == 401
    for path in ('/admin/topics', '/admin/snacks', f'/admin/users/{user_id}/purchases'):
        assert client.get(path, follow_redirects=False).status_code == 303
    csrf = client.post('/api/admin/access/verify/', json={'code': 'test-shared-admin-code'}).json()['data']['csrf_token']

    topics = client.get(paths[0], params={'limit': 1, 'offset': 0}).json()['data']
    assert topics['total_count'] == 2
    assert topics['results'][0]['text'] == '주제 1'
    assert topics['results'][0]['app_visible'] is True
    older = client.get(paths[0], params={'limit': 1, 'offset': 1}).json()['data']
    assert older['results'][0]['text'] == '주제 0'
    assert older['results'][0]['app_visible'] is False
    assert client.get(paths[0], params={'native_language': 'en'}).json()['data']['total_count'] == 0
    assert client.get(paths[0], params={'limit': 101}).status_code == 422

    snacks = client.get(paths[1], params={'content_language': 'en'}).json()['data']
    assert snacks['total_count'] == 1
    assert snacks['results'][0]['knowledge_summary'] == '첫 스낵'
    assert client.get(paths[1], params={'status': 'reserved'}).json()['data']['total_count'] == 1
    assert len(client.get(paths[1], params={'limit': 1}).json()['data']['results']) == 1
    assert len(client.get(paths[1], params={'limit': 1, 'offset': 1}).json()['data']['results']) == 1

    purchases = client.get(paths[2], params={'limit': 2, 'offset': 1}).json()['data']
    assert purchases['total_count'] == 3
    assert [row['transaction_id'] for row in purchases['results']] == ['tx-1', 'tx-0']
    assert purchases['effective']['slot_limit'] >= 1
    assert client.get(f'/api/admin/users/{uuid4()}/purchases/').status_code == 404
    for path in ('/admin/topics', '/admin/snacks', f'/admin/users/{user_id}/purchases'):
        assert 'catalog-prev' in client.get(path).text
    topic_page = client.get('/admin/topics').text
    assert 'name="language_pair"' in topic_page
    assert 'value="ko-en"' in topic_page and 'value="en-ko"' in topic_page
    assert 'name="native_language"' not in topic_page
    assert 'name="target_language"' not in topic_page
    assert 'snack-grid' in client.get('/admin/snacks').text

    topic = older['results'][0]
    topic_path = f"/api/admin/catalog/topics/{topic['id']}/"
    edit_topic = {'expected_version': topic['version'], 'text': '수정된 추천 주제입니다',
                  'first_question': 'What happened?', 'prep_card': None}
    assert client.patch(topic_path, json=edit_topic).status_code == 403
    assert client.patch(topic_path, json=edit_topic, headers={'X-CSRF-Token': csrf}).status_code == 200
    assert client.patch(topic_path, json=edit_topic, headers={'X-CSRF-Token': csrf}).status_code == 409
    changed_topic = client.get(paths[0], params={'limit': 1, 'offset': 1}).json()['data']['results'][0]
    assert changed_topic['app_visible'] is True
    assert client.request('DELETE', topic_path, json={'expected_version': changed_topic['version']},
                          headers={'X-CSRF-Token': csrf}).status_code == 200
    assert client.get(paths[0], params={'archived': True}).json()['data']['total_count'] == 1

    snack = snacks['results'][0]
    snack_path = f'/api/admin/catalog/snacks/{snack_id}/'
    invalid = dict(snack_payload)
    invalid['items'] = [{'label': '영국', 'expression': 'new'}, {'label': '미국', 'expression': 'chips'}]
    assert client.patch(snack_path, json={'expected_version': snack['version'],
        'knowledge_summary': '수정한 스낵', 'payload': invalid},
        headers={'X-CSRF-Token': csrf}).status_code == 422
    edited_payload = {**snack_payload, 'meaning': '감자 스낵'}
    assert client.patch(snack_path, json={'expected_version': snack['version'],
        'knowledge_summary': '수정한 스낵', 'payload': edited_payload},
        headers={'X-CSRF-Token': csrf}).status_code == 200
    assert client.patch(snack_path, json={'expected_version': snack['version'],
        'knowledge_summary': '다시 수정', 'payload': edited_payload},
        headers={'X-CSRF-Token': csrf}).status_code == 409
    updated_snack = client.get(paths[1], params={'content_language': 'en'}).json()['data']['results'][0]
    assert updated_snack['payload']['meaning'] == '감자 스낵'
    assert client.request('DELETE', snack_path, json={'expected_version': updated_snack['version']},
                          headers={'X-CSRF-Token': csrf}).status_code == 200
    assert client.get(paths[1], params={'status': 'archived'}).json()['data']['total_count'] == 1
    assert client.request('DELETE', snack_path, json={'expected_version': updated_snack['version']},
                          headers={'X-CSRF-Token': csrf}).status_code == 409
    assert client.request('DELETE', f"/api/admin/catalog/snacks/{client.get(paths[1], params={'status': 'reserved'}).json()['data']['results'][0]['id']}/",
                          json={'expected_version': client.get(paths[1], params={'status': 'reserved'}).json()['data']['results'][0]['version']},
                          headers={'X-CSRF-Token': csrf}).status_code == 409
    assert all(topic.id != changed_topic['id'] for topic in WeeklyTopicRepository(db).random_topics('ko', 'en'))
    assert LanguageSnackRepository(db).list_published('en') == []
    assert client.get(paths[2]).json()['data']['total_count'] == 3


def test_prepared_topic_edit_validates_card_and_syncs_question():
    engine = create_engine('sqlite://', connect_args={'check_same_thread': False}, poolclass=StaticPool)
    Base.metadata.create_all(engine)
    db = sessionmaker(bind=engine)()
    batch = WeeklyTopicBatchModel(id=str(uuid4()), native_language='ko', target_language='en',
                                  week_start=date(2026, 10, 5))
    card = {'summary': '일상 경험을 함께 이야기해요', 'directions': [
        {'direction': direction, 'title': f'대화 방향 {index}',
         'description': f'일상 경험을 나누는 방향 {index}',
         'first_questions': [f'What did you enjoy about activity {index} on day {number}?' for number in range(3)],
         'first_question_translations': [f'활동 {index}의 {number}번째 날에 무엇이 좋았나요?' for number in range(3)]}
        for index, direction in enumerate(('CASUAL_CHAT', 'DEBATE', 'EXPLANATION_PRACTICE'))]}
    row = WeeklyTopicModel(id=str(uuid4()), batch=batch, text='여행 경험을 이야기해요',
                           first_question=card['directions'][0]['first_questions'][0],
                           prep_card=card, position=0)
    db.add(row)
    db.commit()
    from domains.admin.catalog import topic_version
    version = topic_version(row)
    from pytest import raises
    with raises(ValueError):
        update_topic(db, row.id, expected_version=version, text='새로운 여행 경험을 이야기해요',
                     first_question=None, prep_card=card)
    updated_card = {**card, 'summary': '새로운 여행 경험을 함께 이야기해요'}
    update_topic(db, row.id, expected_version=version, text='새로운 여행 경험을 이야기해요',
                 first_question=None, prep_card=updated_card)
    db.refresh(row)
    assert row.prep_card['summary'] == updated_card['summary']
    assert row.first_question == updated_card['directions'][0]['first_questions'][0]
    from domains.admin.catalog import list_topics
    listed = list_topics(db, native_language='ko', target_language='en', archived=False,
                         limit=20, offset=0)['results'][0]
    assert len(listed['prep_card']['directions']) == 3
    assert all(len(direction['first_questions']) == 3
               for direction in listed['prep_card']['directions'])
