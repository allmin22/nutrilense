# Nutrilense

**건강기능식품 광고 캡처 한 장으로, 광고 문구를 식약처 공공데이터와 대조해 주는 앱**

> 광고 속 "깊은 잠", "체지방 쫙", "완치" 같은 문구가 식약처가 그 제품에 **인정한 기능성** 범위 안에 있는지,
> 법령에서 문제 삼는 유형의 표현은 없는지를 **근거와 함께** 보여줍니다.
> Nutrilense는 제품을 평가하거나 점수를 매기지 않고, **공공데이터와 법령 기준의 대조 결과**만 보여줍니다.

한동대학교 모바일 앱 개발 수업 프로젝트 · Flutter + Firebase

---

## 주요 기능

| 단계 | 내용 |
| --- | --- |
| 1. 광고 업로드 | 갤러리에서 광고 캡처를 고르면 분석이 시작됩니다 |
| 2. 광고 읽기 | Gemini(멀티모달 LLM)가 제품명·업체·효능 문구를 읽고 문구 종류를 분류합니다 |
| 3. 제품 확인 | 식약처 품목제조신고 데이터(약 4만 2천 건)에서 제품 후보를 찾아 사용자가 확인합니다 |
| 4. 대조 리포트 | 5개 항목 체크리스트로 결과를 보여줍니다 |

**리포트 5개 항목**

1. **건강기능식품 신고 여부**: 식약처 품목제조신고 DB 조회 결과
2. **기능성 문구 대조**: 광고 문구 ↔ 그 제품의 인정 기능성
   - ✅ 일치 · 🟨 인정 문구보다 강한 표현 · 🟥 인정 목록에 없음 · 🟥 DB 미조회 제품의 효능 주장
3. **질병·과장 표현 확인**: 식품표시광고법 제8조 기준 유형 (질병 예방·치료, 의약품 오인, 기간·수치 단정, 건강기능식품 오인, 전문가 추천)
4. **표시·광고 심의필 표기**: 광고에 심의 번호가 보이는지
5. **섭취 시 주의사항**: 식약처 신고 원문

그 밖에 보관함(밀어서 삭제), 원본 광고 확대 보기, 마이페이지(대조 문구 분포 차트, 프로필 캐릭터), Google·게스트 로그인을 지원합니다.

## 동작 구조

```mermaid
sequenceDiagram
    participant App as Flutter 앱
    participant ST as Storage
    participant FS as Firestore
    participant A as analyzeAd
    participant C as compareClaims
    participant G as Gemini

    App->>ST: 광고 이미지 업로드 (ads/{uid}/{id}.jpg)
    App->>FS: reports/{id} 생성 (status: analyzing)
    FS-->>A: 문서 생성 이벤트
    A->>G: 광고 읽기 (제품명·업체·문구)
    A->>A: 식약처 DB에서 제품 후보 찾기 (rapidfuzz)
    A->>FS: status: needs_product + candidates
    FS-->>App: 실시간 반영 → 제품 확인 화면
    App->>FS: selectedProduct 저장 (status: comparing)
    FS-->>C: 문서 변경 이벤트
    C->>G: 인정 기능성 목록과 문구 대조
    C->>C: 금지 표현 규칙 검사
    C->>FS: status: done + result
    FS-->>App: 실시간 반영 → 리포트
```

- 앱은 Firestore 문서를 **만들고, 제품을 고르고, 지켜보기만** 합니다. 분석은 전부 서버(Cloud Functions)가 합니다.
- Gemini 키는 앱에 없고 서버의 Secret Manager에만 있습니다.
- 분석 결과 필드는 보안 규칙으로 **서버만 쓸 수 있어** 사용자가 결과를 조작할 수 없습니다.

## 기술 스택

| 영역 | 사용 |
| --- | --- |
| 앱 | Flutter (Material 3), provider |
| 인증 | Firebase Authentication (Google, 익명) |
| 데이터 | Cloud Firestore, Cloud Storage |
| 서버 | Cloud Functions for Firebase (Python 3.11, 2nd gen, asia-northeast3) |
| AI | Gemini API (google-genai) + pydantic 구조화 출력 |
| 매칭 | rapidfuzz (제품명 유사도) |
| 공공데이터 | 식품안전나라 Open API `I0030` 건강기능식품 품목제조신고 |

### 사용한 오픈소스

**앱 (pub.dev)**

| 분야 | 패키지 |
| --- | --- |
| Firebase | firebase_core, firebase_auth, cloud_firestore, firebase_storage |
| 로그인·기본 | google_sign_in, image_picker, provider |
| 디자인 | google_fonts (Noto Sans KR), material_symbols_icons, gap |
| 애니메이션 | lottie, flutter_animate |
| 인터랙션 | photo_view, flutter_slidable |
| 마이페이지 | fl_chart, random_avatar |

**서버·데이터 (PyPI)**: firebase-functions, firebase-admin, google-genai, pydantic, rapidfuzz, easyocr(비교 실험)

각 패키지의 라이선스는 pub.dev / PyPI 페이지를 따릅니다.

## 데이터 구조

### Firestore

| 컬렉션 | 필드 | 쓰는 쪽 |
| --- | --- | --- |
| `users/{uid}` | nickname, createdAt | 앱 (본인) |
| `reports/{id}` | uid, imagePath, status, createdAt | 앱 (생성) |
| | selectedProduct | 앱 (제품 선택) |
| | extracted, candidates, matchState | 서버 `analyzeAd` |
| | result {summary, items}, errorReason | 서버 `compareClaims` |

`status`: `analyzing` → `needs_product` → `comparing` → `done` (실패 시 `stopped`)

### Storage

- `ads/{uid}/{reportId}.jpg`: 본인만 접근, 10MB 이하 이미지

## 폴더 구조

```
lib/                 Flutter 앱
  screens/           홈, 분석 흐름, 제품 확인, 리포트, 보관함, 마이페이지, 로그인
  services/          인증, 사용자, 리포트(Firestore·Storage), 분석기
  models/ widgets/ theme.dart
functions/           Cloud Functions (Python)
  main.py            analyzeAd, compareClaims
  core.py            분석 로직 (광고 읽기, 제품 매칭, 문구 대조, 규칙 검사)
  rules.json         금지 표현 규칙표
  data/              식약처 제품 데이터 (정제본)
tools/               데이터 준비·로컬 테스트 스크립트 (tools/README.md)
firestore.rules  storage.rules  firestore.indexes.json
```

## 실행 방법

### 준비물

- Flutter SDK, Android Studio(에뮬레이터), Python 3.11, Firebase CLI
- Firebase 프로젝트 (Blaze 요금제: Cloud Functions 사용)
- [Google AI Studio](https://aistudio.google.com/) Gemini API 키
- [식품안전나라](https://www.foodsafetykorea.go.kr/) Open API 인증키 (데이터를 새로 받을 때만)

### 1. 앱

```bash
flutter pub get
flutterfire configure      # 자신의 Firebase 프로젝트로 연결
flutter run
```

### 2. 서버 (Cloud Functions)

```bash
cd functions
python -m venv venv
venv\Scripts\activate            # macOS/Linux: source venv/bin/activate
pip install -r requirements.txt
cd ..

firebase functions:secrets:set GEMINI_API_KEY
firebase deploy --only functions,firestore,storage
```

### 3. 식약처 데이터 갱신 (선택)

```bash
# MFDS_KEY 환경 변수에 식품안전나라 인증키
python tools/download_mfds.py I0030
python tools/build_index.py
python tools/make_functions_data.py
firebase deploy --only functions
```

### 로컬에서 분석만 테스트

```bash
pip install -r tools/requirements.txt
# GEMINI_API_KEY 환경 변수 설정 후
python tools/pipeline_test.py 광고이미지.png
```

## 데이터 출처와 근거

- 식품의약품안전처 식품안전나라 Open API: `I0030` 건강기능식품 품목제조신고(원재료)
- 「식품 등의 표시·광고에 관한 법률」 제8조 및 같은 법 시행령 [별표 1]
- 식약처 고시 「식품등의 부당한 표시 또는 광고의 내용 기준」

## 한계와 안내

- 리포트는 **대조 결과**이며 법적 판단·제품 평가가 아닙니다.
- 식약처 DB에서 조회되지 않는다고 해서 건강기능식품이 아니라는 뜻은 아닙니다. 수입 제품, 다른 이름으로 신고된 제품, 데이터 기준일 이후 신고된 제품일 수 있습니다.
- 광고 읽기와 문구 대조는 AI가 수행하므로 오류가 있을 수 있습니다. 원문과 인정 기능성을 함께 보여주어 사용자가 직접 확인할 수 있게 했습니다.
