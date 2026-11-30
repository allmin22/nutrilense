"""오픈소스 OCR로 광고 글자 읽기 → (선택) Gemini는 '정리'만 → Gemini 이미지 직접 읽기 결과와 비교

비교하는 두 방식:
  A. 지금 방식   : 이미지 ──────────────────→ Gemini (읽기 + 정리)          결과: ads/pipeline/ (pipeline_test.py)
  B. 오픈소스 OCR: 이미지 → EasyOCR/PaddleOCR (읽기) → Gemini (정리, 텍스트만)  결과: ads/out_<engine>/

준비 (한 번만, 둘 중 하나부터 해도 됨):
  EasyOCR  : pip install easyocr                 (PyTorch가 같이 설치되어 시간이 좀 걸림)
  PaddleOCR: pip install paddlepaddle paddleocr  (안 되면 PaddleOCR 공식 설치 문서의 CPU 명령 사용)

사용법:
  # 1) OCR만 (Gemini 안 씀, 무료, 503 걱정 없음) → ads/ocr/<engine>/ad1.txt
  #    + ads/pipeline/(A 방식 결과)의 제품명·문구를 OCR이 읽었는지 바로 비교
  python tools/ocr_test.py --engine easyocr
  # 2) OCR + Gemini 정리 → ads/out_easyocr/ad1.json, 그리고 A 방식 결과와 비교표 출력
  python tools/ocr_test.py --engine easyocr --structure
  # 특정 파일만
  python tools/ocr_test.py --engine paddle ads/ad1.png
"""
import argparse
import json
import pathlib
import sys
import time

from rapidfuzz import fuzz

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADS = ROOT / 'ads'
sys.path.insert(0, str(ROOT / 'functions'))
import core  # noqa: E402


# ---------------------------------------------------------------- OCR 엔진
class EasyOcrEngine:
    name = 'easyocr'

    def __init__(self):
        import easyocr  # 처음 실행할 때 한국어 모델을 자동으로 내려받음
        self.reader = easyocr.Reader(['ko', 'en'], gpu=False)

    def read(self, path):
        # 결과: [(상자 좌표, 글자, 신뢰도), ...]
        res = self.reader.readtext(str(path), detail=1, paragraph=False)
        boxes = [(min(p[1] for p in box), min(p[0] for p in box), text, conf) for box, text, conf in res]
        return _lines(boxes)


class PaddleOcrEngine:
    name = 'paddle'

    def __init__(self):
        from paddleocr import PaddleOCR  # PaddleOCR 3.x
        self.ocr = PaddleOCR(
            lang='korean',                       # 한국어 인식 모델
            use_doc_orientation_classify=False,  # 문서 방향 보정 끔 (광고 캡처는 이미 바로 서 있음)
            use_doc_unwarping=False,             # 문서 왜곡 펴기 끔
            use_textline_orientation=False,
        )

    def read(self, path):
        boxes = []
        for res in self.ocr.predict(str(path)):
            r = res.json.get('res', res.json) if hasattr(res, 'json') else res
            for text, score, poly in zip(r['rec_texts'], r['rec_scores'], r['rec_polys']):
                boxes.append((min(p[1] for p in poly), min(p[0] for p in poly), text, score))
        return _lines(boxes)


def _lines(boxes, min_conf=0.3):
    """상자들을 위→아래, 같은 줄이면 왼쪽→오른쪽 순서로 이어 붙여 줄 단위 텍스트로"""
    boxes = sorted((b for b in boxes if b[3] >= min_conf), key=lambda b: (b[0], b[1]))
    lines, cur, cur_y = [], [], None
    for y, x, text, _ in boxes:
        if cur_y is not None and abs(y - cur_y) > 12:   # 12px 이상 차이 나면 다음 줄
            lines.append(' '.join(t for _, t in sorted(cur)))
            cur = []
        cur.append((x, text))
        cur_y = y if cur_y is None or abs(y - cur_y) > 12 else cur_y
    if cur:
        lines.append(' '.join(t for _, t in sorted(cur)))
    return '\n'.join(lines)


ENGINES = {'easyocr': EasyOcrEngine, 'paddle': PaddleOcrEngine}


# ---------------------------------------------------------------- Gemini 정리 (텍스트만)
def structure(text):
    """OCR 텍스트를 Gemini에 보내 서버와 같은 형식(JSON)으로 정리 (functions/core.py 사용)"""
    prompt = core.EXTRACT_PROMPT.replace('광고 이미지에서 글자를 정확히 옮겨 적는 도우미다',
                                         '광고 이미지를 OCR로 읽은 텍스트를 정리하는 도우미다') + """
추가 규칙 (OCR 텍스트용):
- OCR은 글자를 잘못 읽을 수 있다. 명백한 오타만 고치고, 확실하지 않으면 그대로 둔다.
- 줄 순서가 섞여 있을 수 있다. 의미가 이어지는 줄끼리만 합친다.
- 텍스트가 거의 없거나 의미 있는 문장이 없으면 readable=false.

OCR 텍스트:
""" + text
    return core.gemini([prompt], core.Extracted, log=lambda m: print('   ', m))


# ---------------------------------------------------------------- 비교
def compare(a, b):
    """A(Gemini 이미지) vs B(OCR+Gemini) — 정답 데이터가 생기기 전까지는 서로 얼마나 같은지만 본다"""
    def claims(x, kinds=('function', 'disease')):
        return [c['text'] if isinstance(c, dict) else c
                for c in x.get('claims', []) if not isinstance(c, dict) or c.get('type') in kinds]
    name_sim = fuzz.ratio(a.get('productName') or '', b.get('productName') or '')
    ca, cb = claims(a), claims(b)
    # A의 대조 대상 문구가 B에서도 (거의 같은 글자로) 나왔는지
    found = sum(1 for t in ca if any(fuzz.ratio(t, u) >= 85 for u in cb))
    return name_sim, found, len(ca), len(cb)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('files', nargs='*', help='광고 이미지 (없으면 ads/ 안의 이미지 전부)')
    ap.add_argument('--engine', choices=ENGINES, default='easyocr')
    ap.add_argument('--structure', action='store_true', help='OCR 결과를 Gemini로 정리하고 비교까지')
    args = ap.parse_args()

    files = [pathlib.Path(f) for f in args.files] or sorted(
        p for p in ADS.iterdir() if p.suffix.lower() in ('.png', '.jpg', '.jpeg', '.webp'))
    t = time.time()
    engine = ENGINES[args.engine]()
    print(f'{args.engine} 준비 완료 ({time.time() - t:.1f}초, 처음엔 모델 다운로드로 오래 걸림)')

    ocr_dir = ADS / 'ocr' / args.engine
    out_dir = ADS / f'out_{args.engine}'
    ocr_dir.mkdir(parents=True, exist_ok=True)
    rows = []
    for f in files:
        t = time.time()
        text = engine.read(f)
        ocr_sec = time.time() - t
        (ocr_dir / f'{f.stem}.txt').write_text(text, encoding='utf-8')
        print(f'\n=== {f.name}  OCR {ocr_sec:.1f}초, {len(text.splitlines())}줄 → {ocr_dir.name}/{f.stem}.txt')
        print('\n'.join('  | ' + line for line in text.splitlines()[:25]))

        a_path = ADS / 'pipeline' / f'{f.stem}.json'   # pipeline_test.py 결과 (Gemini가 이미지를 직접 읽음)
        if not args.structure:
            if a_path.exists():
                a = json.loads(a_path.read_text(encoding='utf-8')).get('extracted') or {}
                flat = text.replace('\n', ' ')
                items = [(a.get('productName') or '', '제품명')] + [
                    (c['text'] if isinstance(c, dict) else c, c.get('type', '') if isinstance(c, dict) else '')
                    for c in a.get('claims', [])]
                hit = 0
                for t, kind in items:
                    if not t:
                        continue
                    sc = fuzz.partial_ratio(t.replace(' ', ''), flat.replace(' ', ''))
                    hit += sc >= 85
                    print(f'  {"✅" if sc >= 85 else "❌"} {sc:3.0f}  [{kind}] {t}')
                rows.append((f.stem, hit, len([t for t, _ in items if t]), ocr_sec))
            continue
        t = time.time()
        data, model = structure(text)
        if data is None:
            print('  Gemini 정리 실패 (모든 모델이 바쁨)')
            continue
        out_dir.mkdir(exist_ok=True)
        (out_dir / f'{f.stem}.json').write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
        print(f'  Gemini 정리 ({model}, {time.time() - t:.1f}초): {data.get("productName")!r}, 문구 {len(data.get("claims", []))}개')

        if a_path.exists():
            a = json.loads(a_path.read_text(encoding='utf-8')).get('extracted') or {}
            rows.append((f.stem, a.get('productName'), data.get('productName'), *compare(a, data), ocr_sec))

    if rows and not args.structure:
        print(f'\n\n===== Gemini 없이 비교: A(Gemini가 읽은 제품명·문구)가 {args.engine} OCR 글자 안에 있는지 =====')
        for stem, hit, total, sec in rows:
            print(f'{stem}: {hit}/{total} 읽음 (OCR {sec:.1f}초)')
        print('※ 85점 이상이면 OCR도 그 문구를 거의 그대로 읽었다는 뜻. ❌인 문구는 원본 광고를 보고 누가 맞았는지 확인하세요.')
    elif rows:
        print(f'\n\n===== 비교: A(Gemini가 이미지 직접 읽기) vs B({args.engine} + Gemini 정리) =====')
        print('광고 | A 제품명 | B 제품명 | 제품명 유사도 | A의 대조 문구 중 B에도 있는 것 | B 대조 문구 수 | OCR 시간')
        for stem, an, bn, sim, found, na, nb, sec in rows:
            print(f'{stem} | {an} | {bn} | {sim:.0f} | {found}/{na} | {nb} | {sec:.1f}초')
        print('\n※ 정답이 아니라 "두 방식이 얼마나 같은지"예요. 다른 부분은 원본 광고를 보고 누가 맞았는지 확인하세요.')


if __name__ == '__main__':
    main()
