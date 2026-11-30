"""식품안전나라 Open API에서 서비스별 전체 데이터를 받아 mfds_raw/{서비스}.json 으로 저장.

사용법 (프로젝트 폴더에서):
    python tools/download_mfds.py                 # 키가 없으면 sample 키로 5건만 (모양 확인용)
    $env:MFDS_KEY = "발급받은키"
    python tools/download_mfds.py I0030           # 제품 목록 (MVP에 필요한 것)
    python tools/download_mfds.py I0030 I2710     # 여러 개도 가능
"""
import json
import os
import sys
import time
import urllib.request

KEY = os.environ.get('MFDS_KEY', 'sample')
BASE = 'http://openapi.foodsafetykorea.go.kr/api'
PAGE = 1000          # 한 번에 받을 건수
RETRY = 3            # 실패하면 다시 시도할 횟수
OUT_DIR = 'mfds_raw'


def fetch(svc, start, end):
    url = f'{BASE}/{KEY}/{svc}/json/{start}/{end}'
    for attempt in range(1, RETRY + 1):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                body = json.load(r)[svc]
            result = body.get('RESULT', {})
            if result.get('CODE') != 'INFO-000':
                print(f'  [{svc}] {start}-{end}: {result}')
            return int(body.get('total_count', 0)), body.get('row', [])
        except Exception as e:  # 네트워크 오류, 일시적 서버 오류
            print(f'  [{svc}] {start}-{end} 실패 ({attempt}/{RETRY}): {e}')
            time.sleep(2 * attempt)
    raise RuntimeError(f'{svc} {start}-{end} 를 받지 못했습니다')


def download(svc):
    print(f'{svc} 받는 중... (키: {"sample" if KEY == "sample" else "발급키"})')
    total, rows = fetch(svc, 1, 5 if KEY == 'sample' else PAGE)
    if KEY != 'sample':
        for start in range(PAGE + 1, total + 1, PAGE):
            end = min(start + PAGE - 1, total)
            rows += fetch(svc, start, end)[1]
            print(f'  {end}/{total}')
            time.sleep(0.3)  # 서버에 부담 주지 않기
    os.makedirs(OUT_DIR, exist_ok=True)
    path = f'{OUT_DIR}/{svc}.json'
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(rows, f, ensure_ascii=False)
    print(f'{svc}: 전체 {total}건 중 {len(rows)}건 → {path}')
    if rows:
        print('  필드:', list(rows[0].keys()))


if __name__ == '__main__':
    for svc in sys.argv[1:] or ['I0030']:
        download(svc)
