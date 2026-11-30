"""mfds_raw/I0030.json → mfds_raw/products.json (제품 후보 검색 + 기능성 대조용)

사용법 (download_mfds.py I0030 다음에):
    python tools/build_index.py
만든 products.json 은 Storage 의 mfds/ 폴더에 올린다 (에뮬레이터 UI 또는 Firebase 콘솔).
"""
import json
import random
import re


def load(svc):
    with open(f'mfds_raw/{svc}.json', encoding='utf-8') as f:
        return json.load(f)


def norm(s):
    """검색용: 공백·괄호·기호 제거, 소문자"""
    return re.sub(r'[\s()\[\]{}\-_·･,./+&]', '', s or '').lower()


def split_functions(text):
    """기능성 문구를 한 줄씩 나눔. 실제 데이터 형식 예:
    '①면역력 증진②피로개선', '⑴ 면역력 …\\n  ⑵ …', '[비타민C] ①…', '1. …', '(가) …'
    '·'로 이어 쓴 문장은 한 줄로 두고, 문구 대조는 LLM에 맡긴다."""
    if not text:
        return []
    text = text.replace('도음울', '도움을')                       # 원본 오타
    text = re.sub(r'\[[^\]]{1,30}\]', '\n', text)                  # [비타민C] 같은 원료 이름표
    text = re.sub(r'[①-⑳⑴-⒇]|\(\d+\)|\([가-하]\)|^\s*\d+[.)]\s*',
                  '\n', text, flags=re.M)
    lines = [l.strip(' ,.;\r\t-') for l in text.split('\n')]
    return [l for l in lines if len(l) > 2]


def main():
    products, skipped = [], 0
    for r in load('I0030'):
        name = r.get('PRDLST_NM') or ''
        # 다른 제품용 원료 신고, 수출 전용 제품은 광고에 나올 일이 없으므로 제외
        if '원료로 사용' in (r.get('NTK_MTHD') or '') or '수출용' in name:
            skipped += 1
            continue
        products.append({
            'reportNo': r.get('PRDLST_REPORT_NO', ''),
            'name': name,
            'company': r.get('BSSH_NM', ''),             # 제조사 (광고 브랜드와 다를 수 있음)
            'category': r.get('PRDLST_CDNM', ''),         # 품목분류 (제품 확인 화면 배지)
            'key': norm(name),
            'companyKey': norm(r.get('BSSH_NM')),
            'functions': split_functions(r.get('PRIMARY_FNCLTY')),
            'functionsRaw': r.get('PRIMARY_FNCLTY', ''),  # 리포트 '원문' 표시용
            'caution': r.get('IFTKN_ATNT_MATR_CN', ''),
            'rawMaterials': r.get('INDIV_RAWMTRL_NM', ''),
            'updated': r.get('LAST_UPDT_DTM', ''),
        })

    with open('mfds_raw/products.json', 'w', encoding='utf-8') as f:
        json.dump(products, f, ensure_ascii=False)
    print(f'products {len(products)}건 저장 (원료용·수출용 {skipped}건 제외)')

    no_func = sum(1 for p in products if not p['functions'])
    print(f'기능성 문구가 비어 있는 제품: {no_func}건')

    print('\n무작위 5개 — 기능성이 잘 나뉘었는지 눈으로 확인하세요')
    for p in random.sample(products, min(5, len(products))):
        print(f"- {p['name']} [{p['category']}]")
        for fn in p['functions']:
            print(f'    · {fn}')


if __name__ == '__main__':
    main()
