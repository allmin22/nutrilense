# tools — 데이터 준비·테스트 스크립트 (앱·서버 배포에는 포함되지 않음)

프로젝트 폴더(nutrilense)에서 실행합니다. 키는 코드에 쓰지 말고 환경 변수로만 넘기세요.
분석 로직 본체는 `functions/core.py` 하나이고, 여기 스크립트들은 그걸 내 컴퓨터에서 불러 써요.

| 파일 | 하는 일 | 실행 |
| --- | --- | --- |
| download_mfds.py | 식품안전나라 I0030 전체 다운로드 → mfds_raw/I0030.json | `$env:MFDS_KEY="키"; python tools/download_mfds.py I0030` |
| build_index.py | 정제 → mfds_raw/products.json | `python tools/build_index.py` |
| make_functions_data.py | products.json → functions/data/products_slim.json.gz (서버용, 약 4MB) | `python tools/make_functions_data.py` 후 `firebase deploy --only functions` |
| pipeline_test.py | 광고 이미지 → 리포트를 서버와 같은 코드로 로컬 실행 (배포 전 확인용) | `$env:GEMINI_API_KEY="키"; python tools/pipeline_test.py ads/ad1.png` |
| ocr_test.py | 오픈소스 OCR(EasyOCR/PaddleOCR)과 Gemini 읽기 비교 실험 (발표 자료용) | `python tools/ocr_test.py --engine easyocr` |
| eval_rules.py | 식약처 적발 문구(ads/labels)를 2·3번 카드가 얼마나 잡는지 측정 + 정상 광고 오탐 확인 | `python tools/eval_rules.py --regex-only` / `python tools/eval_rules.py` |

자주 바꾸는 파일 (모두 `functions/` 안, 고친 뒤 `firebase deploy --only functions`)
- `functions/core.py` — 프롬프트, 제품 매칭, 문구 대조
- `functions/rules.json` — 금지 표현 규칙표 (단 하나의 원본)
- `functions/.env` — 사용할 Gemini 모델 순서

추가 패키지: `pip install -r tools/requirements.txt` (download/build 는 설치 없이 실행 가능)
