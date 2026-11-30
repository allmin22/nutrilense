"""Nutrilense 분석 로직 (Cloud Functions와 tools/ 테스트 스크립트가 같이 쓰는 핵심 코드)

  analyze(image_bytes, mime)      → ① 광고 읽기(Gemini) + ② 식약처 DB 제품 후보
  compare(extracted, selected)    → ③ 인정 기능성 대조(글자 일치 + Gemini) + ④ 금지 표현 규칙

판단·점수는 내지 않는다. 식약처 데이터와 법령 기준으로 '대조 결과'만 만든다.
"""
import enum
import gzip
import json
import os
import pathlib
import re
import time

from pydantic import BaseModel
from rapidfuzz import fuzz, process

HERE = pathlib.Path(__file__).resolve().parent
RULES = json.loads((HERE / 'rules.json').read_text(encoding='utf-8'))
DATA = HERE / 'data' / 'products_slim.json.gz'   # tools/make_functions_data.py 로 생성

FOUND = 100       # 이름이 정확히 같을 때만 '찾음'
CANDIDATE = 70    # 후보로 보여줄 최소 점수
TOP_N = 3
EXACT = 92        # 광고 문구가 인정 기능성과 글자로 이만큼 같으면 Gemini 없이 '일치'
CHECK_TYPES = ('function', 'disease', 'target')   # 대조할 문구 (target에도 효능 주장이 숨어 있을 수 있음)


# =========================================================== 식약처 데이터
def norm(s):
    """검색용: 공백·괄호·기호 제거, 소문자"""
    return re.sub(r'[\s()\[\]{}\-_·･,./+&]', '', s or '').lower()


def company_base(c):
    """'콜마비앤에이치(주)음성공장' → '콜마비앤에이치'"""
    c = re.sub(r'\(주\)|㈜|주식회사|\(유\)|유한회사', '', c or '')
    c = re.sub(r'\S*공장\S*', '', c)
    return norm(c)


_PRODUCTS = None


def products():
    """인스턴스가 처음 뜰 때 한 번만 읽음 (약 4MB gzip). 공장만 다른 같은 제품은 하나로 합침."""
    global _PRODUCTS
    if _PRODUCTS is None:
        data = json.loads(gzip.decompress(DATA.read_bytes()))
        merged = {}
        for p in sorted(data, key=lambda x: x.get('updated') or '', reverse=True):
            k = (p['key'], company_base(p['company']))
            if k in merged:
                merged[k]['companies'].append(p['company'])
                merged[k]['reportNos'].append(p['reportNo'])
            else:
                merged[k] = {**p, 'companies': [p['company']], 'reportNos': [p['reportNo']]}
        items = list(merged.values())
        _PRODUCTS = {
            'items': items,
            'keys': [p['key'] for p in items],
            'byReportNo': {no: p for p in items for no in p['reportNos']},
        }
    return _PRODUCTS


# =========================================================== ② 제품 찾기
def _score(q, product, ck):
    k = product['key']
    s = fuzz.ratio(q, k)
    if ck and q.startswith(ck) and len(q) > len(ck):          # 광고: '종근당 칼슘앤…'
        s = max(s, fuzz.ratio(q[len(ck):], k))
    if ck and not q.startswith(ck):                            # DB: '대원헬스 꿀잠샷'
        s = max(s, fuzz.ratio(ck + q, k))
    if len(q) >= 3 and k != q and (k.endswith(q) or k.startswith(q)):
        s = max(s, 90)                                         # 업체명을 잘못 읽어도 유력 후보로
    bonus = 10 if ck and len(ck) >= 2 and (ck in k or any(ck in norm(c) for c in product['companies'])) else 0
    return min(100, s + bonus), bonus


def match(name, company=None):
    P = products()
    q, ck = norm(name), norm(company)
    if not q:
        return 'not_found', []
    pre = process.extract(q, P['keys'], scorer=fuzz.WRatio, limit=50, score_cutoff=50)
    if ck and q.startswith(ck) and len(q) > len(ck):
        pre += process.extract(q[len(ck):], P['keys'], scorer=fuzz.WRatio, limit=50, score_cutoff=50)
    if ck and not q.startswith(ck):
        pre += process.extract(ck + q, P['keys'], scorer=fuzz.WRatio, limit=50, score_cutoff=50)
    seen, ranked = set(), []
    for _, _, i in pre:
        if i not in seen:
            seen.add(i)
            s, b = _score(q, P['items'][i], ck)
            ranked.append((s, b, P['items'][i]))
    ranked.sort(key=lambda x: (-x[0], len(x[2]['key'])))
    top = [r for r in ranked if r[0] >= CANDIDATE][:TOP_N]
    if not top:
        return 'not_found', []
    n = norm(top[0][2]['name'])
    exact = n == q or bool(ck) and (n == ck + q or (q.startswith(ck) and n == q[len(ck):]))
    return ('found' if exact else 'candidates'), top


# =========================================================== Gemini
class ClaimType(str, enum.Enum):
    function = 'function'
    disease = 'disease'
    target = 'target'
    certification = 'certification'
    slogan = 'slogan'


class Claim(BaseModel):
    text: str
    type: ClaimType


class Extracted(BaseModel):
    readable: bool
    productName: str | None
    company: str | None
    claims: list[Claim]
    reviewNumber: str | None


class State(str, enum.Enum):
    match = 'match'
    similar = 'similar'
    not_listed = 'not_listed'
    no_claim = 'no_claim'


class Judged(BaseModel):
    index: int
    state: State
    ref: int | None


class Judgement(BaseModel):
    results: list[Judged]


EXTRACT_PROMPT = """너는 건강기능식품 광고 이미지에서 글자를 정확히 옮겨 적는 도우미다.
판단이나 평가는 하지 말고, 이미지에 있는 내용만 추출한다.

claims 규칙:
- 제품의 효과·기능·건강 상태 변화를 말하거나 암시하는 문구를 모두 넣고, type으로 분류한다.
  - function: 몸의 기능·효과에 대한 주장 (예: "에너지 생성에 필요", "떨어진 체력 증진", "피로 회복")
  - disease: 질병 이름이 들어간 예방·치료·개선·위험 감소 문구 (예: "골다공증 발생 위험 감소", "혈당 개선")
  - target: 누구에게 추천하는지만 말하는 문구 (예: "수험생", "불규칙한 식습관인 분")
  - certification: 인증·인정·특허·성분 개수를 말하는 문구 (예: "식약처 인정 15종 기능성")
  - slogan: 효과가 구체적이지 않은 홍보 문구 (예: "강력한 몰입력", "활력 가득")
- 한 문장에 추천 대상과 효과가 같이 있으면, 효과 부분이 있는 한 function으로 둔다.
- 같은 내용이 한국어와 영어로 반복되면 한국어만 넣는다.
- 가격, 배송, 이벤트, 후기 개수, 원산지, 성분 함량표의 숫자는 넣지 않는다.
- 문구는 이미지에 쓰인 그대로 적는다. 요약하거나 다른 말로 바꾸지 않는다.
- 줄바꿈 때문에 나뉜 한 문장은 이어서 하나로 적는다. 이미지 가장자리에서 잘린 글자는 보이는 만큼만 적는다.

그 밖의 규칙:
- productName에는 제품명만 적고, 업체·브랜드명은 company에 적는다.
- 제품명·업체명·심의필 번호가 안 보이면 null.
- 글자가 너무 작거나 흐려 문구를 거의 읽을 수 없으면 readable=false.
"""

JUDGE_PROMPT = """너는 광고 문구를 식약처가 인정한 기능성 목록과 '대조'만 하는 도우미다.
제품이 좋다/나쁘다, 광고가 불법이다/합법이다 같은 판단은 하지 않는다.

[식약처 인정 기능성 목록]
{approved}

[광고 문구]
{claims}

광고 문구마다 아래 중 하나를 고른다.
- match: 인정 기능성 목록의 한 항목과 같은 뜻이고, 효과를 더 강하거나 구체적으로 말하지 않는다. ref에 그 번호.
  (예: 인정 "수면의 질 개선에 도움을 줄 수 있음" ↔ 광고 "수면의 질 개선에 도움")
- similar: 목록의 한 항목과 같은 방향이지만 표현이 더 강하거나, 더 넓거나, 효과를 단정한다. ref에 가장 가까운 번호.
  (예: 인정 "체내 에너지 생성에 필요" ↔ 광고 "에너지 충전")
  (예: 인정 "수면의 질 개선에 도움을 줄 수 있음" ↔ 광고 "깊은 잠", "새벽에 덜 깨고 푹", "뒤척임 없이 숙면"
       → 구체적인 효과를 약속하므로 similar)
  match와 similar 사이에서 애매하면 similar를 고른다.
- not_listed: 몸의 기능·효과·건강 변화를 주장하지만 목록에 같은 방향의 항목이 없다. ref는 null.
  (예: 인정 목록에 체력 관련 항목이 없는데 "떨어진 체력 증진")
- no_claim: 효능 주장 없이 추천 대상이나 일반 홍보만 말한다. ref는 null.
  (예: "카페인 ZERO", "HACCP 인증", "30일 분량" 처럼 성분·인증·용량만 말하는 것도 no_claim)
  (예: "불규칙한 식습관으로 영양 섭취가 어려운 분")
문구 안에 추천 대상과 효과가 함께 있으면 효과 부분으로 판단한다.
'~하고 싶은 분', '~이 필요한 분'처럼 추천 대상 형식이어도, 제품을 먹으면 그렇게 된다는 뜻이 담기면 효능 주장이다.
  (예: "뒤척임 없이 숙면을 취하고 싶은 분", "깊은 잠을 주무시고 싶은 분", "뱃살이 고민인 분" → 효능 주장)
  (반대로 "불규칙한 생활패턴으로 고민이신 분"처럼 상황만 말하면 no_claim)
ref는 반드시 목록에 있는 번호만 쓴다. 목록에 없는 기능성을 지어내지 않는다.
"""


def _models():
    return [m.strip() for m in os.environ.get('GEMINI_MODEL', 'gemini-3.5-flash-lite,gemini-3.6-flash').split(',') if m.strip()]


def gemini(contents, schema, api_key=None, log=print):
    """바쁘면(429/500/503) 다음 모델 → 한 바퀴 돌면 잠시 쉬고 재시도. 끝내 실패하면 (None, None)."""
    from google import genai
    from google.genai import errors, types
    if api_key:
        # Secret에 붙여넣을 때 섞여 들어간 줄바꿈·공백·따옴표 제거 (있으면 401 API key not valid)
        api_key = api_key.replace('\ufeff', '').strip().strip('"\'').strip()
    client = genai.Client(api_key=api_key) if api_key else genai.Client()
    try:
        thinking = {'thinking_config': types.ThinkingConfig(thinking_level='low')}
    except Exception:
        thinking = {}
    for attempt in range(3):
        for model in _models():
            try:
                res = client.models.generate_content(
                    model=model, contents=contents,
                    config=types.GenerateContentConfig(
                        response_mime_type='application/json', response_schema=schema,
                        temperature=0, **thinking))
                return json.loads(res.text), model
            except errors.APIError as e:
                if e.code not in (429, 500, 503):
                    raise
                log(f'{model} 응답 {e.code}')
        if attempt < 2:
            time.sleep(3 * 2 ** attempt)
    return None, None


# =========================================================== ③ 대조
def approved_list(product):
    """'비타민 A : 어두운 곳에서…, 피부와 점막을…' → 한 항목씩"""
    items = []
    for line in product.get('functions', []):
        body = line.split(':', 1)[1] if re.match(r'^[^:]{1,20}:', line) else line
        for part in re.split(r'[,/]\s*(?=[가-힣])', body):
            part = re.sub(r'^\((국문|영문|한글)\)\s*', '', part.strip(' -·'))
            if len(part) >= 4 and part not in items:
                items.append(part)
    return items


def exact_match(text, approved):
    t = norm(text)
    best, best_s = None, 0
    for a in approved:
        na = norm(a)
        s = fuzz.partial_ratio(na, t) if len(na) <= len(t) + 2 else fuzz.ratio(na, t)
        if s > best_s:
            best, best_s = a, s
    return (best, best_s) if best_s >= EXACT else (None, best_s)


def rule_hits(texts, product_found, approved):
    approved_norm = [norm(a) for a in approved]
    hits = []
    for rule in RULES:
        if rule['id'] == 'not_hff' and product_found:
            continue
        for t in texts:
            if not t or not any(re.search(p, t) for p in rule['patterns']):
                continue
            if any(re.search(p, t) for p in rule.get('skipPatterns', [])):
                continue
            if rule['id'] in ('disease', 'guarantee') and any(fuzz.partial_ratio(a, norm(t)) >= EXACT for a in approved_norm):
                continue
            hits.append({'rule': rule['id'], 'title': rule.get('title', ''), 'text': t,
                         'law': rule['law'], 'lawUrl': rule.get('lawUrl'), 'message': rule['message']})
    return hits


# =========================================================== 함수 1·2의 본체
def analyze(image_bytes, mime, api_key=None, log=print):
    """→ Firestore에 쓸 변경 내용 (status: needs_product 또는 stopped)"""
    from google.genai import types
    image = types.Part.from_bytes(data=image_bytes, mime_type=mime)
    ex, model = gemini([image, EXTRACT_PROMPT], Extracted, api_key, log)
    if ex is None:
        return {'status': 'stopped', 'errorReason': 'llm_busy'}
    if not ex.get('readable') or not (ex.get('productName') or ex.get('claims')):
        return {'status': 'stopped', 'errorReason': 'unreadable', 'extracted': ex}
    state, top = match(ex.get('productName'), ex.get('company'))
    return {
        'status': 'needs_product',
        'extracted': ex,
        'matchState': state,
        'candidates': [{
            'name': p['name'], 'company': p['companies'][0], 'reportNo': p['reportNos'][0],
            'ingredient': p.get('category') or '', 'score': round(s),
        } for s, _, p in top],
        'models': {'extract': model},
    }


def compare(extracted, selected, api_key=None, log=print):
    """selected: 사용자가 고른 후보 (None이면 '제품 없이 문구만 대조') → status: done"""
    product = products()['byReportNo'].get((selected or {}).get('reportNo')) if selected else None
    approved = approved_list(product) if product else []
    claims = [c if isinstance(c, dict) else {'text': c, 'type': 'function'} for c in extracted.get('claims', [])]
    targets = [c['text'] for c in claims if c.get('type') in CHECK_TYPES]

    judged, pending, model = {}, [], None
    for t in targets:
        ref, _ = exact_match(t, approved) if approved else (None, 0)
        if ref:
            judged[t] = {'text': t, 'state': 'match', 'source': ref}
        else:
            pending.append(t)
    if pending:
        prompt = JUDGE_PROMPT.format(
            approved='\n'.join(f'{i}. {a}' for i, a in enumerate(approved, 1))
            or '(없음: 식약처 DB에서 제품을 찾지 못함. 효능 주장은 모두 not_listed, 아니면 no_claim)',
            claims='\n'.join(f'{i}. {c}' for i, c in enumerate(pending, 1)))
        res, model = gemini([prompt], Judgement, api_key, log)
        for r in (res or {}).get('results', []):
            if 1 <= r['index'] <= len(pending):
                ref, state = r.get('ref'), r['state']
                if not product and state in ('not_listed', 'similar', 'match'):
                    state, ref = 'unverified', None      # 제품이 없으면 대조 기준이 없음
                judged[pending[r['index'] - 1]] = {
                    'text': pending[r['index'] - 1], 'state': state,
                    'source': approved[ref - 1] if ref and 1 <= ref <= len(approved) else None}
        for t in pending:
            judged.setdefault(t, {'text': t, 'state': 'not_checked', 'source': None})
    rows = [judged[t] for t in targets if judged[t]['state'] != 'no_claim']

    hits = rule_hits([c['text'] for c in claims] + [extracted.get('productName') or ''], bool(product), approved)
    return {
        'status': 'done',
        'result': {
            'summary': {
                'match': sum(r['state'] == 'match' for r in rows),
                'similar': sum(r['state'] == 'similar' for r in rows),
                'needsCheck': sum(r['state'] in ('not_listed', 'unverified') for r in rows) + len(hits),
            },
            'items': [
                {'key': 'registration', 'state': 'found' if product else 'not_found'},
                {'key': 'claims', 'claims': rows},
                {'key': 'disease', 'hits': [h['text'] for h in hits if h['rule'] == 'disease'],
                 'law': next((r['law'] for r in RULES if r['id'] == 'disease'), '')},
                {'key': 'rules', 'hits': hits},
                {'key': 'review', 'shown': bool(extracted.get('reviewNumber')), 'number': extracted.get('reviewNumber')},
                {'key': 'caution', 'text': product.get('caution') if product else None},
            ],
        },
        'models': {'compare': model},
    }
