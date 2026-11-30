"""광고 이미지 → 리포트를 내 컴퓨터에서 돌려보기 (서버와 똑같은 코드: functions/core.py)

프롬프트·규칙·매칭을 고칠 때 배포 전에 여기서 먼저 확인한다.
  [1] core.analyze()  = 서버 analyzeAd     (① 광고 읽기 ② 제품 후보)
  [2] 사용자 선택 흉내 (찾음 또는 90점 이상이면 1순위, 아니면 '제품 없이 문구만 대조')
  [3] core.compare()  = 서버 compareClaims (③ 인정 기능성 대조 ④ 금지 표현 규칙)

준비:  pip install -r tools/requirements.txt
       $env:GEMINI_API_KEY = "키"
사용법:
    python tools/pipeline_test.py ads/ad1.png
    python tools/pipeline_test.py (Get-ChildItem ads -File).FullName
결과: ads/pipeline/ad1.json  (Firestore 리포트 문서와 같은 모양)
"""
import json
import mimetypes
import pathlib
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'functions'))
import core  # noqa: E402

OUT = ROOT / 'ads' / 'pipeline'
LABEL = {'match': '✅ 일치', 'similar': '🟨 유사', 'not_listed': '🟥 목록에 없음',
         'unverified': '🟥 대조 불가 (제품 미조회인데 효능 주장)', 'not_checked': '❔ 대조 못 함'}


def run(path):
    p = pathlib.Path(path)
    doc = {'imagePath': f'ads/{p.name}', 'status': 'analyzing', 'selectedProduct': None}
    print(f'\n=== {p.name}')

    t = time.time()
    doc.update(core.analyze(p.read_bytes(), mimetypes.guess_type(p.name)[0] or 'image/jpeg', log=lambda m: print('   ', m)))
    print(f'[1] analyzeAd     {time.time() - t:5.1f}초  → status={doc["status"]}  {doc.pop("models", "")}')
    if doc['status'] == 'stopped':
        print(f'    분석 중단: {doc.get("errorReason")}')
        return doc
    ex = doc['extracted']
    print(f'    광고 제품명: {ex.get("productName")}  /  업체: {ex.get("company")}  /  문구 {len(ex.get("claims", []))}개')
    print(f'    제품 후보 ({doc["matchState"]}): ' + (', '.join(f'{c["name"]}({c["score"]})' for c in doc['candidates']) or '없음'))

    c = doc['candidates']
    doc['selectedProduct'] = c[0] if c and (doc['matchState'] == 'found' or c[0]['score'] >= 90) else None
    doc['status'] = 'comparing'
    print(f'[2] 사용자 선택    → {doc["selectedProduct"]["name"] if doc["selectedProduct"] else "제품 없이 문구만 대조"}')

    t = time.time()
    doc.update(core.compare(ex, doc['selectedProduct'], log=lambda m: print('   ', m)))
    print(f'[3] compareClaims {time.time() - t:5.1f}초  → status={doc["status"]}  {doc.pop("models", "")}')
    items = {i['key']: i for i in doc['result']['items']}
    for row in items['claims']['claims']:
        print(f'    {LABEL.get(row["state"], row["state"])}  "{row["text"]}"' + (f'  ↳ {row["source"]}' if row.get('source') else ''))
    for h in items['rules']['hits']:
        print(f'    ⚠️ [{h["rule"]}] "{h["text"]}"')
    print(f'    요약: {doc["result"]["summary"]}')
    return doc


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    OUT.mkdir(parents=True, exist_ok=True)
    for i, path in enumerate(sys.argv[1:]):
        if i:
            time.sleep(4)   # 무료 등급 분당 한도
        started = time.time()
        doc = run(path)
        out = OUT / f'{pathlib.Path(path).stem}.json'
        out.write_text(json.dumps(doc, ensure_ascii=False, indent=2), encoding='utf-8')
        print(f'    전체 {time.time() - started:.1f}초 → ads/pipeline/{out.name}')


if __name__ == '__main__':
    main()
