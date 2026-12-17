"""Blender로 만든 장식 FBX를 Roblox에 모델 에셋으로 올리고, 올라간 모델(.rbxm)을 다시 내려받는다.

사용법:
  python3 tools/deploy/upload_models.py <FBX 폴더> <내려받을 폴더> <id> [<id> ...]
  예) python3 tools/deploy/upload_models.py assets/models/decorations build/models LuckyFish EnterKey

- <FBX 폴더>/<id>.fbx 를 올린다. 이미 올린 것은 <내려받을 폴더>/uploaded.json 에 에셋 ID가 남아 있어 다시 올리지 않는다.
- 올린 뒤 <내려받을 폴더>/<id>.rbxm 으로 내려받는다. 이 파일을 tools/deploy/insert_models.luau 가 플레이스에 넣는다.
- API 키: 환경변수 ROBLOX_API_KEY (Claude 클라우드 세션에서는 프록시가 넣으므로 비워 둔다).
  키에 Assets API의 Read·Write 권한이 있어야 한다(없으면 "User not authenticated").
- 만든 사람: 환경변수 ROBLOX_CREATOR_USER_ID (기본: 게임 주인 계정 11255412415)
"""
import json
import os
import subprocess
import sys
import time

API_KEY = os.environ.get("ROBLOX_API_KEY", "proxy-injected")
CREATOR = os.environ.get("ROBLOX_CREATOR_USER_ID", "11255412415")


def curl(args):
    out = subprocess.run(["curl", "-s", "-H", f"x-api-key: {API_KEY}"] + args, capture_output=True, check=True)
    return out.stdout


def upload(fbx_path, name):
    request = json.dumps({
        "assetType": "Model",
        "displayName": name,
        "description": "Tree_deco decoration model",
        "creationContext": {"creator": {"userId": CREATOR}},
    })
    body = json.loads(curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets",
                            "--form-string", f"request={request}",
                            "-F", f"fileContent=@{fbx_path};type=model/fbx"]))
    if "path" not in body:
        raise SystemExit(f"[{name}] 올리기 실패: {body}")
    op = body["path"]
    for _ in range(90):
        res = json.loads(curl([f"https://apis.roblox.com/assets/v1/{op}"]))
        if res.get("done"):
            if "response" not in res:
                raise SystemExit(f"[{name}] 처리 실패: {res}")
            return res["response"]["assetId"]
        time.sleep(2)
    raise SystemExit(f"[{name}] 처리가 끝나지 않았습니다: {op}")


def download(asset_id, path):
    for _ in range(30):
        res = json.loads(curl([f"https://apis.roblox.com/asset-delivery-api/v1/assetId/{asset_id}"]))
        if "location" in res:
            subprocess.run(["curl", "-sf", "--compressed", "-o", path, res["location"]], check=True)
            return
        time.sleep(4)  # 막 올린 에셋은 잠시 뒤에 받을 수 있다
    raise SystemExit(f"{asset_id} 내려받기 실패: {res}")


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    src, dst, names = sys.argv[1], sys.argv[2], sys.argv[3:]
    os.makedirs(dst, exist_ok=True)
    record_path = os.path.join(dst, "uploaded.json")
    record = json.load(open(record_path)) if os.path.exists(record_path) else {}
    for name in names:
        if name not in record:
            record[name] = upload(os.path.join(src, name + ".fbx"), name)
            json.dump(record, open(record_path, "w"), indent=1)
            print(f"[올림] {name} -> {record[name]}")
        download(record[name], os.path.join(dst, name + ".rbxm"))
        print(f"[받음] {name}.rbxm")


main()
