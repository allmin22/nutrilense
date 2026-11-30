"""Nutrilense Cloud Functions (Python)

앱은 Firestore의 reports/{id} 문서만 만들고 바꾼다. 분석은 문서 변화에 반응해서 서버가 한다.

  [analyzeAd]     reports/{id} 생성(status=analyzing)        → ① 광고 읽기 ② 제품 후보 → needs_product
  [compareClaims] status가 comparing으로 바뀜(사용자 제품 선택) → ③ 대조 ④ 금지 표현    → done

Gemini 키는 코드에 없다: `firebase functions:secrets:set GEMINI_API_KEY` 로 Secret Manager에 저장.
"""
import mimetypes
import traceback

from firebase_admin import firestore, initialize_app, storage
from firebase_functions import firestore_fn, logger, options
from firebase_functions.params import SecretParam

import core

initialize_app()

GEMINI_API_KEY = SecretParam('GEMINI_API_KEY')

# Firestore가 서울(asia-northeast3)에 있으니 함수도 같은 곳에서 실행
options.set_global_options(
    region='asia-northeast3',
    max_instances=5,              # 비용 안전장치: 동시에 뜨는 서버 수 제한
    memory=options.MemoryOption.GB_1,
    timeout_sec=120,
)


def _log(msg):
    logger.info(msg)


def _fail(ref, reason):
    ref.update({'status': 'stopped', 'errorReason': reason})


@firestore_fn.on_document_created(document='reports/{reportId}', secrets=[GEMINI_API_KEY])
def analyzeAd(event: firestore_fn.Event[firestore_fn.DocumentSnapshot | None]) -> None:
    snap = event.data
    if snap is None:
        return
    data = snap.to_dict() or {}
    if data.get('status') != 'analyzing':
        return
    ref = snap.reference
    try:
        path = data['imagePath']                               # ads/{uid}/{id}.jpg
        blob = storage.bucket().blob(path)
        image = blob.download_as_bytes()
        mime = mimetypes.guess_type(path)[0] or 'image/jpeg'
        update = core.analyze(image, mime, api_key=GEMINI_API_KEY.value, log=_log)
        models = update.pop('models', {})
        logger.info(f'analyzeAd {event.params["reportId"]}: {update["status"]} {models}')
        ref.update(update)
    except Exception:
        logger.error(traceback.format_exc())
        _fail(ref, 'server_error')


@firestore_fn.on_document_updated(document='reports/{reportId}', secrets=[GEMINI_API_KEY])
def compareClaims(event: firestore_fn.Event[firestore_fn.Change[firestore_fn.DocumentSnapshot]]) -> None:
    before = event.data.before.to_dict() or {}
    after = event.data.after.to_dict() or {}
    # 사용자가 제품을 고른 순간(… → comparing)에만 실행. 우리가 done으로 바꿀 때 다시 실행되지 않게.
    if not (after.get('status') == 'comparing' and before.get('status') != 'comparing'):
        return
    ref = event.data.after.reference
    try:
        update = core.compare(after.get('extracted') or {}, after.get('selectedProduct'),
                              api_key=GEMINI_API_KEY.value, log=_log)
        models = update.pop('models', {})
        logger.info(f'compareClaims {event.params["reportId"]}: {update["result"]["summary"]} {models}')
        ref.update(update)
    except Exception:
        logger.error(traceback.format_exc())
        _fail(ref, 'server_error')
