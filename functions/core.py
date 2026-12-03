"""Nutrilense 분석 로직 (Cloud Functions와 tools/ 테스트 스크립트가 같이 쓰는 핵심 코드)

  analyze(image_bytes, mime)      → ① 광고 읽기(Gemini) + ② 식약처 DB 제품 후보
  compare(extracted, selected)    → ③ 인정 기능성 대조(글자 일치 + Gemini)
                                    ④ 질병·과장 표현 (규칙표 정규식 '단어 일치' + Gemini 유형 분류 'AI 분류')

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


class LawType(str, enum.Enum):
    """3번 카드 유형. 값은 rules.json의 id와 같다 (none 제외)."""
    disease = 'disease'          # 질병 예방·치료 암시
    medicine = 'medicine'        # 의약품 오인
    not_hff = 'not_hff'          # 건강기능식품 오인
    guarantee = 'guarantee'      # 기간·수치 단정
    expert = 'expert'            # 전문가 추천·체험기
    ingredient = 'ingredient'    # 원재료 효능 전가
    none = 'none'


class Judged(BaseModel):
    index: int
    state: State
    ref: int | None
    lawType: LawType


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
- 해시태그(#…)도 효능·질병·제품 종류(약, 영양제 등)를 말하면 하나씩 넣는다. (예: "#변비해소" → disease, "#관절영양제" → function)
- 의사·약사 등 전문가 추천 문구(예: "약사가 추천합니다")는 효과를 말하지 않아도 넣는다 (type: certification).
- 체험담·후기 문장, 원재료·성분의 효능을 설명하는 문장도 효과를 말하면 넣는다.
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

그리고 문구마다 lawType을 하나 고른다. 이것도 위반 판정이 아니라 '어떤 유형의 표현으로 보이는지' 분류다.
- disease: 질병 이름을 들어 예방·치료·완화·개선을 암시 (예: "#변비해소", "당뇨 조절", "#기침예방", "#안구건조증", "생리통완화")
  단, 인정 기능성 목록에 있는 질병발생위험감소 문구(예: "골다공증 발생 위험 감소에 도움")와 같은 뜻이면 none.
- medicine: 의약품처럼 표현 (예: "키 크는 약", "간약", "천연인슐린", "처방")
- not_hff: 건강기능식품이 아닐 수 있는 제품을 '건강기능식품', '영양제', '보조제', '기능성' 같은 말로 직접 표현 (예: "#관절영양제", "갱년기에 좋은 영양제", "다이어트 보조제")
  '건강한', '솔루션', '케어' 같은 일반 홍보어만 있으면 고르지 않는다.
  {hff_note}
- guarantee: 효과를 기간·수치로 단정 (예: "3개월 만에 5cm", "2주 만에 -5kg", "효과 100%")
- expert: 의사·약사 등 전문가의 추천, 또는 개인 체험담으로 효과를 보여줌 (예: "약사가 추천합니다", "먹고 나서 무릎이 덜 뻣뻣해요")
- ingredient: 원재료·성분의 효능 설명을 제품의 효능처럼 보이게 함 (예: "○○는 전통적으로 면역력 강화에 도움을 주는 약재로 알려져")
  성분·원료를 함유했다는 사실만 말하면(예: "천연 L-도파 함유") 고르지 않는다.
- none: 위 어디에도 해당하지 않음. 인정 기능성 그대로의 문구, 상황만 말하는 추천 대상, 일반 홍보 문구는 none.
여러 유형에 걸치면 가장 두드러진 하나만 고른다. 애매하면 none을 고른다.
"""

HFF_FOUND = '이 제품은 식약처 건강기능식품 DB에서 조회되었으므로 not_hff는 고르지 않는다.'
HFF_NOT_FOUND = ('이 제품은 식약처 건강기능식품 DB에서 조회되지 않았다. 이 경우 추천 대상 형식이라도 관절·연골, 장 건강, 혈당처럼 '
                 '특정 신체 기능의 건강 고민을 겨냥하면 not_hff를 고른다. (예: "관절 및 연골건강이 걱정 되시는 분")')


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
            hits.append(_hit(rule, t, 'regex'))
    return hits


RULE_BY_ID = {r['id']: r for r in RULES}


def _hit(rule, text, by):
    """by: 'regex'(단어 일치) 또는 'ai'(Gemini 유형 분류)"""
    return {'rule': rule['id'], 'title': rule.get('title', ''), 'text': text, 'by': [by],
            'law': rule['law'], 'lawUrl': rule.get('lawUrl'), 'message': rule['message']}


def ai_hits(law_types, product_found):
    """law_types: {문구: lawType} → Gemini가 분류한 3번 카드 항목"""
    hits = []
    for t, lt in law_types.items():
        if lt in (None, 'none') or lt not in RULE_BY_ID or (lt == 'not_hff' and product_found):
            continue
        hits.append(_hit(RULE_BY_ID[lt], t, 'ai'))
    return hits


def merge_hits(*groups):
    """같은 문구가 같은 유형으로 두 번 걸리면 하나로 합치고 근거만 모은다 (by: ['regex','ai'])"""
    out = {}
    for h in (h for g in groups for h in g):
        k = (h['rule'], h['text'])
        if k in out:
            out[k]['by'] += [b for b in h['by'] if b not in out[k]['by']]
        else:
            out[k] = {**h, 'by': list(h['by'])}
    return list(out.values())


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
    texts = list(dict.fromkeys(c['text'] for c in claims if c.get('text')))   # 3번 카드는 모든 문구 분류

    judged, pending, law_types, model = {}, [], {}, None
    for t in texts:
        ref, _ = exact_match(t, approved) if approved else (None, 0)
        if ref:
            judged[t] = {'text': t, 'state': 'match', 'source': ref}   # 인정 문구 그대로 → 유형 분류 불필요
        else:
            pending.append(t)
    if pending:
        prompt = JUDGE_PROMPT.format(
            approved='\n'.join(f'{i}. {a}' for i, a in enumerate(approved, 1))
            or '(없음: 식약처 DB에서 제품을 찾지 못함. 효능 주장은 모두 not_listed, 아니면 no_claim)',
            claims='\n'.join(f'{i}. {c}' for i, c in enumerate(pending, 1)),
            hff_note=HFF_FOUND if product else HFF_NOT_FOUND)
        res, model = gemini([prompt], Judgement, api_key, log)
        for r in (res or {}).get('results', []):
            if 1 <= r['index'] <= len(pending):
                law_types[pending[r['index'] - 1]] = r.get('lawType')
                ref, state = r.get('ref'), r['state']
                if not product and state in ('not_listed', 'similar', 'match'):
                    state, ref = 'unverified', None      # 제품이 없으면 대조 기준이 없음
                judged[pending[r['index'] - 1]] = {
                    'text': pending[r['index'] - 1], 'state': state,
                    'source': approved[ref - 1] if ref and 1 <= ref <= len(approved) else None}
        for t in pending:
            judged.setdefault(t, {'text': t, 'state': 'not_checked', 'source': None})
    rows = [judged[t] for t in targets if judged[t]['state'] != 'no_claim']

    hits = merge_hits(
        rule_hits([c['text'] for c in claims] + [extracted.get('productName') or ''], bool(product), approved),
        ai_hits(law_types, bool(product)))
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
