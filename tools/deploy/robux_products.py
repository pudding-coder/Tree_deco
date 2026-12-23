#!/usr/bin/env python3
"""로벅스 상품을 Roblox에 등록하고 가격을 맞춘다.

사용법: python3 tools/deploy/robux_products.py [--on-sale] [--managed] [--dry-run]
  - 가격은 src/shared/Config.luau의 ROBUX_PRICES(효과는 TREE_EFFECT_ROBUX_PRICE)를 쓴다.
  - ROBUX_IDS에 id가 없으면 새로 만들고 id를 Config에 바로 적는다. 있으면 이름·설명·가격·아이콘만 고친다.
  - 게임패스는 게임 페이지에서도 살 수 있어서, 코드를 게시하기 전에는 판매를 끈 채로 만든다.
    게시한 뒤 --on-sale로 다시 돌리면 모든 상품의 판매를 켠다. 옵션 없이 돌리면 판매 상태는 건드리지 않는다.
  - --managed: 자동 가격 최적화·지역별 가격(Managed pricing)을 켠다. 계정 주인이 대시보드에서 먼저 약관에 동의해야 한다.
  - 상품은 만들면 지울 수 없다(판매 중지만 가능). 아이콘은 assets/robux/<key>.png
API 키는 프록시가 넣는다. 필요한 권한: game-pass:write, developer-product:write
"""
import json, pathlib, re, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parents[2]
CONFIG = ROOT / 'src/shared/Config.luau'
UNIVERSE = 10776362805
API = 'https://apis.roblox.com'
PASS = f'{API}/game-passes/v1/universes/{UNIVERSE}/game-passes'
PRODUCT = f'{API}/developer-products/v2/universes/{UNIVERSE}/developer-products'

# key는 src/shared/RobuxProducts.luau와 같다. (주소, 이름, 설명)
ITEMS = {
    'PassLuck': (PASS, '행운 게임패스', '레어 이상 장식이 나올 확률이 영구히 1.5배가 됩니다. 물약과 함께 쓰면 합쳐서 최대 2배입니다. 자세한 확률은 게임 안의 확률 정보에서 볼 수 있습니다.'),
    'PassAuto': (PASS, '자동 돌리기 게임패스', '룰렛 창을 열어 두면 룰렛을 알아서 계속 돌립니다. 영구히 쓸 수 있습니다.'),
    'PassSpeed': (PASS, '속도 게임패스', '룰렛이 도는 시간과 무료 룰렛 대기 시간이 영구히 15% 줄어듭니다.'),
    'Spin50': (PRODUCT, '룰렛 50회', '바로 돌릴 수 있는 룰렛 50회입니다. 결과는 무작위이며, 확률은 게임 안의 확률 정보에서 볼 수 있습니다.'),
    'Spin300': (PRODUCT, '룰렛 300회', '바로 돌릴 수 있는 룰렛 300회입니다. 결과는 무작위이며, 확률은 게임 안의 확률 정보에서 볼 수 있습니다.'),
    'Potion1': (PRODUCT, '물약 1개', '10분 동안 레어 이상 확률이 1.5배가 되고 룰렛이 빨라집니다.'),
    'Potion5': (PRODUCT, '물약 5개', '50분 동안 레어 이상 확률이 1.5배가 되고 룰렛이 빨라집니다.'),
    'BagExpand': (PRODUCT, '가방 확장', '가방이 영구히 25칸 늘어납니다.'),
    'EffectMagicCircle': (PRODUCT, '트리 효과: 마법진', '내 트리에 켜는 꾸미기입니다. 영구히 쓸 수 있습니다.'),
    'EffectLightning': (PRODUCT, '트리 효과: 벼락 맞는 트리', '내 트리에 켜는 꾸미기입니다. 영구히 쓸 수 있습니다.'),
}


def block(text, name):
    m = re.search(r'Config\.%s = \{[^\n]*\n(.*?)^\}' % name, text, re.S | re.M)
    return m.group(1)


def read_config():
    text = CONFIG.read_text(encoding='utf8')
    num = lambda b: {k: int(v.replace('_', '')) for k, v in re.findall(r'^\s*(\w+) = ([\d_]+)', b, re.M)}
    prices = num(block(text, 'ROBUX_PRICES'))
    prices.update({'Effect' + k: v for k, v in num(block(text, 'TREE_EFFECT_ROBUX_PRICE')).items()})
    return prices, num(block(text, 'ROBUX_IDS'))


def write_id(key, value):
    text = CONFIG.read_text(encoding='utf8')
    text = re.sub(r'(Config\.ROBUX_IDS = \{\n.*?)(^\})', lambda m: f'{m[1]}\t{key} = {value},\n{m[2]}', text, count=1, flags=re.S | re.M)
    CONFIG.write_text(text, encoding='utf8')


def call(method, url, fields, icon):
    cmd = ['curl', '-s', '-X', method, '-H', 'x-api-key: x', '-w', '\n%{http_code}', url]
    for k, v in fields.items():
        cmd += ['--form-string', f'{k}={v}']
    if icon.exists():
        cmd += ['-F', f'imageFile=@{icon};type=image/png']
    body, code = subprocess.run(cmd, capture_output=True, text=True, check=True).stdout.rsplit('\n', 1)
    return int(code), body


def main():
    on_sale, dry = '--on-sale' in sys.argv, '--dry-run' in sys.argv
    prices, ids = read_config()
    for key, (url, name, desc) in ITEMS.items():
        fields = {'name': name, 'description': desc, 'price': prices[key]}
        if '--managed' in sys.argv:
            fields['isManagedPricingEnabled'] = 'true'
        icon = ROOT / f'assets/robux/{key}.png'
        known = ids.get(key)
        if on_sale:
            fields['isForSale'] = 'true'
        elif not known:
            fields['isForSale'] = 'false' if url == PASS else 'true'
        print(f'[{"고침" if known else "새로 만듦"}] {key} {name} R$ {prices[key]}', known or '')
        if dry:
            continue
        code, body = call('PATCH' if known else 'POST', f'{url}/{known}' if known else url, fields, icon)
        if code not in (200, 204):
            sys.exit(f'실패 {code}: {body}')
        if not known:
            data = json.loads(body)
            new = data.get('gamePassId') or data.get('productId')
            write_id(key, new)
            print('   id', new, '판매', data.get('isForSale'), '자동 가격', data.get('isManagedPricingEnabled'), data.get('priceInformation'))
        time.sleep(0.5)  # 초당 3번까지


if __name__ == '__main__':
    main()
