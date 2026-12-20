"""Blender에서 구운 텍스처(PNG)를 Roblox에 이미지로 올리고, MeshPart.TextureID에 넣을 이미지 ID를 적어 둔다.

사용법:
  python3 tools/deploy/upload_textures.py <PNG 폴더> <기록 폴더> <이름> [<이름> ...]
  예) python3 tools/deploy/upload_textures.py assets/models/food build/models FriedSmelt SmeltSkewer

- <PNG 폴더>/<이름>.png 를 데칼(Decal)로 올린다. Open Cloud는 이미지를 데칼로만 받으므로,
  올린 데칼을 내려받아 그 안의 이미지 ID(TextureID에 쓰는 값)를 꺼낸다.
- 결과는 <기록 폴더>/textures.json 에 {이름: 이미지 ID}로 남는다. 이미 있는 이름은 다시 올리지 않는다
  (텍스처를 바꿨으면 그 이름 줄을 지우고 다시 돌린다).
- API 키·만든 사람은 upload_models.py와 같다 (ROBLOX_API_KEY, ROBLOX_CREATOR_USER_ID).
"""
import json
import os
import re
import subprocess
import sys
import time

API_KEY = os.environ.get("ROBLOX_API_KEY", "proxy-injected")
CREATOR = os.environ.get("ROBLOX_CREATOR_USER_ID", "11255412415")


def curl(args):
    out = subprocess.run(["curl", "-s", "-H", f"x-api-key: {API_KEY}"] + args, capture_output=True, check=True)
    return out.stdout


def upload(png_path, name):
    request = json.dumps({
        "assetType": "Decal",
        "displayName": name,
        "description": "Tree_deco texture",
        "creationContext": {"creator": {"userId": CREATOR}},
    })
    body = json.loads(curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets",
                            "--form-string", f"request={request}",
                            "-F", f"fileContent=@{png_path};type=image/png"]))
    if "path" not in body:
        raise SystemExit(f"[{name}] 올리기 실패: {body}")
    for _ in range(60):
        res = json.loads(curl([f"https://apis.roblox.com/assets/v1/{body['path']}"]))
        if res.get("done"):
            if "response" not in res:
                raise SystemExit(f"[{name}] 처리 실패: {res}")
            return res["response"]["assetId"]
        time.sleep(2)
    raise SystemExit(f"[{name}] 처리가 끝나지 않았습니다")


def image_id(decal_id):
    """데칼 에셋(XML) 안의 Texture url에서 이미지 ID를 꺼낸다"""
    for _ in range(30):
        res = json.loads(curl([f"https://apis.roblox.com/asset-delivery-api/v1/assetId/{decal_id}"]))
        if "location" in res:
            xml = subprocess.run(["curl", "-sf", "--compressed", res["location"]], capture_output=True, check=True).stdout.decode()
            m = re.search(r"id=(\d+)", xml)
            if m:
                return m.group(1)
        time.sleep(3)
    raise SystemExit(f"{decal_id}: 이미지 ID를 찾지 못했습니다")


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    src, dst, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(dst, exist_ok=True)
    record_path = os.path.join(dst, "textures.json")
    record = json.load(open(record_path)) if os.path.exists(record_path) else {}
    for name in names:
        if name in record:
            print(f"[있음] {name} -> 이미지 {record[name]}")
            continue
        decal = upload(os.path.join(src, name + ".png"), name)
        record[name] = image_id(decal)
        json.dump(record, open(record_path, "w"), indent=1)
        print(f"[올림] {name}: 데칼 {decal} -> 이미지 {record[name]}")


main()
