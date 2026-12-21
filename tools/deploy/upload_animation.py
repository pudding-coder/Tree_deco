"""KeyframeSequence(.rbxm)를 Roblox 애니메이션 에셋으로 올리고 ID를 적어 둔다.

사용법:
  python3 tools/deploy/upload_animation.py <파일.rbxm> <이름>
  예) python3 tools/deploy/upload_animation.py assets/animations/EatBite.rbxm EatBite

- 결과 ID는 build/models/animations.json 에 {이름: ID}로 남고 화면에도 찍힌다. 코드(예: src/client/EatAnim.luau)에 직접 적는다.
- 게임에서 애니메이션을 틀려면 게임 주인이 올린 것이어야 한다: 만든 사람은 게임 주인 계정(ROBLOX_CREATOR_USER_ID, 기본 11255412415).
- API 키는 upload_models.py와 같다 (ROBLOX_API_KEY, 클라우드 세션에서는 프록시가 넣는다).
"""
import json
import os
import subprocess
import sys
import time

API_KEY = os.environ.get("ROBLOX_API_KEY", "proxy-injected")
CREATOR = os.environ.get("ROBLOX_CREATOR_USER_ID", "11255412415")


def curl(args):
    return subprocess.run(["curl", "-s", "-H", f"x-api-key: {API_KEY}"] + args, capture_output=True, check=True).stdout


def main():
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    path, name = sys.argv[1], sys.argv[2]
    request = json.dumps({
        "assetType": "Animation",
        "displayName": name,
        "description": "Tree_deco animation",
        "creationContext": {"creator": {"userId": CREATOR}},
    })
    body = json.loads(curl(["-X", "POST", "https://apis.roblox.com/assets/v1/assets",
                            "--form-string", f"request={request}",
                            "-F", f"fileContent=@{path};type=model/x-rbxm"]))
    if "path" not in body:
        raise SystemExit(f"올리기 실패: {body}")
    for _ in range(60):
        res = json.loads(curl([f"https://apis.roblox.com/assets/v1/{body['path']}"]))
        if res.get("done"):
            if "response" not in res:
                raise SystemExit(f"처리 실패: {res}")
            asset = res["response"]["assetId"]
            os.makedirs("build/models", exist_ok=True)
            record_path = "build/models/animations.json"
            record = json.load(open(record_path)) if os.path.exists(record_path) else {}
            record[name] = asset
            json.dump(record, open(record_path, "w"), indent=1)
            print(f"[올림] {name} -> rbxassetid://{asset}")
            return
        time.sleep(2)
    raise SystemExit("처리가 끝나지 않았습니다")


main()
