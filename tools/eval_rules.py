"""2·3번 카드가 식약처 적발 문구를 얼마나 잡는지 측정 (+ 정상 광고 오탐 확인)

정답: ads/labels/mfds_*.json 의 flaggedPhrases (식약처 보도자료에서 빨간 박스로 표시된 문구)
정상: ads/ad1~ad9 (3번 카드에 걸리면 오탐 후보로 출력 → 눈으로 확인)

사용법:
    python tools/eval_rules.py --regex-only    # Gemini 없이: 정답 문구에 규칙표(정규식)만 적용. 즉시 끝남
    python tools/eval_rules.py                 # 전체: 이미지 35장을 서버와 같은 코드로 분석 (Gemini 키 필요)
    python tools/eval_rules.py --fresh         # 저장된 분석 결과를 무시하고 다시 분석

전체 모드는 이미지마다 Gemini를 2번 부른다. 결과는 ads/eval/<이미지>.json 에 저장되어
중간에 멈춰도 다시 실행하면 이어서 한다. 프롬프트를 바꿨으면 --fresh.
"""
import argparse
import json
import mimetypes
import pathlib
import re
import sys
import time

from rapidfuzz import fuzz

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'functions'))
import core  # noqa: E402

ADS = ROOT / 'ads'
OUT = ADS / 'eval'
NORMAL = [p for p in sorted(ADS.glob('ad*.*')) if p.is_file()]
FLAG2 = ('similar', 'not_listed', 'unverified')   # 2번 카드에서 '확인 필요' 쪽으로 표시되는 상태


def n(s):
    return re.sub(r'[#\s]', '', core.norm(s))


def same(label, text):
    a, b = n(label), n(text)
    if not a or not b:
        return False
    return fuzz.partial_ratio(a, b) >= 85 if min(len(a), len(b)) >= 3 else a in b


def labels():
    for f in sorted((ADS / 'labels').glob('mfds_*.json')):
        d = json.loads(f.read_text(encoding='utf-8'))
        yield f.stem, d['items']


def regex_only():
    print('규칙표(정규식)만, 정답 문구 기준 — 제품 미조회로 가정\n')
    tot = got = 0
    for name, items in labels():
        g = t = 0
        for it in items:
            for ph in it['flaggedPhrases']:
                t += 1
                g += bool(core.rule_hits([ph], False, []))
        print(f'  {name:10s} {g:3d} / {t}')
        tot, got = tot + t, got + g
    print(f'  {"합계":10s} {got:3d} / {tot}  ({got / tot:.0%})')
    print('\n정상 광고 오탐 후보 (ads/pipeline 의 추출 문구 기준)')
    fp = 0
    for f in sorted((ADS / 'pipeline').glob('ad*.json')):
        d = json.loads(f.read_text(encoding='utf-8'))
        ex = d['extracted']
        for h in core.rule_hits([c['text'] for c in ex['claims']] + [ex.get('productName') or ''],
                                d.get('selectedProduct') is not None, []):
            fp += 1
            print(f'  {f.stem}: [{h["rule"]}] "{h["text"]}"')
    print(f'  → {fp}건')


def run(path, fresh):
    OUT.mkdir(exist_ok=True)
    cache = OUT / f'{path.stem}.json'
    if cache.exists() and not fresh:
        return json.loads(cache.read_text(encoding='utf-8'))
    print(f'  분석 중: {path.name}', flush=True)
    log = lambda m: print('    ', m)  # noqa: E731
    doc = core.analyze(path.read_bytes(), mimetypes.guess_type(path.name)[0] or 'image/png', log=log)
    if doc['status'] == 'needs_product':
        c = doc['candidates']
        sel = c[0] if c and (doc['matchState'] == 'found' or c[0]['score'] >= 90) else None
        doc['selectedProduct'] = sel
        doc.update(core.compare(doc['extracted'], sel, log=log))
    cache.write_text(json.dumps(doc, ensure_ascii=False, indent=1), encoding='utf-8')
    time.sleep(4)   # 무료 등급 분당 요청 한도
    return doc


def parts(doc):
    if doc.get('status') != 'done':
        return [], [], []
    items = {i['key']: i for i in doc['result']['items']}
    claims = [c.get('text', '') for c in doc['extracted'].get('claims', [])] + [doc['extracted'].get('productName') or '']
    card2 = [r['text'] for r in items['claims']['claims'] if r['state'] in FLAG2]
    card3 = items['rules']['hits']
    return claims, card2, card3


def full(fresh):
    print('전체 파이프라인 (광고 읽기 → 제품 찾기 → 2·3번 카드)\n')
    rows, misses = [], []
    T = {'n': 0, 'read': 0, 'c2': 0, 'rx': 0, 'ai': 0, 'any': 0}
    for name, items in labels():
        r = dict.fromkeys(T, 0)
        for it in items:
            doc = run(ADS / it['image'], fresh)
            if doc.get('status') != 'done':
                print(f'  ⚠ {it["image"]}: {doc.get("status")} {doc.get("errorReason", "")}')
            claims, card2, card3 = parts(doc)
            for ph in it['flaggedPhrases']:
                read = any(same(ph, c) for c in claims)
                c2 = any(same(ph, t) for t in card2)
                rx = any(same(ph, h['text']) for h in card3 if 'regex' in h.get('by', ['regex']))
                ai = any(same(ph, h['text']) for h in card3 if 'ai' in h.get('by', []))
                for k, v in (('n', 1), ('read', read), ('c2', c2), ('rx', rx), ('ai', ai), ('any', c2 or rx or ai)):
                    r[k] += v
                if not (c2 or rx or ai):
                    misses.append((it['image'], ph, '광고에서 못 읽음' if not read else '읽었지만 표시 안 됨'))
        rows.append((name, r))
        for k in T:
            T[k] += r[k]
    rows.append(('합계', T))

    print(f'  {"데이터":10s} {"문구":>4s} {"읽음":>5s} {"2번카드":>6s} {"3번 단어":>7s} {"3번 AI":>6s} {"어디든":>6s}')
    for name, r in rows:
        print(f'  {name:10s} {r["n"]:4d} {r["read"]:5d} {r["c2"]:6d} {r["rx"]:7d} {r["ai"]:6d} {r["any"]:6d}'
              f'  ({r["any"] / max(r["n"], 1):.0%})')
    if misses:
        print('\n놓친 문구')
        for img, ph, why in misses:
            print(f'  {img}: "{ph}"  — {why}')

    print('\n정상 광고(ad1~ad9) 3번 카드 — 오탐 후보, 눈으로 확인')
    fp = 0
    for p in NORMAL:
        _, _, card3 = parts(run(p, fresh))
        for h in card3:
            fp += 1
            print(f'  {p.stem}: [{h["title"]} / {"+".join(h.get("by", []))}] "{h["text"]}"')
    print(f'  → {fp}건')


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--regex-only', action='store_true')
    ap.add_argument('--fresh', action='store_true')
    a = ap.parse_args()
    regex_only() if a.regex_only else full(a.fresh)
