"""Functions에 넣을 식약처 데이터 만들기: mfds_raw/products.json(66MB) → functions/data/products_slim.json.gz(약 4MB)
필요한 필드만 남긴다. build_index.py를 다시 돌렸으면 이것도 다시 실행하고 배포.

    python tools/make_functions_data.py
"""
import gzip
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
KEEP = ('reportNo', 'name', 'company', 'category', 'key', 'functions', 'caution', 'updated')

src = ROOT / 'mfds_raw' / 'products.json'
dst = ROOT / 'functions' / 'data' / 'products_slim.json.gz'
dst.parent.mkdir(parents=True, exist_ok=True)
products = json.loads(src.read_text(encoding='utf-8'))
slim = [{k: p.get(k) for k in KEEP} for p in products]
dst.write_bytes(gzip.compress(json.dumps(slim, ensure_ascii=False, separators=(',', ':')).encode(), 9))
print(f'{len(slim):,}건 → {dst.relative_to(ROOT)} ({dst.stat().st_size / 1024 / 1024:.1f}MB)')
