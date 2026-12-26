#!/usr/bin/env python3
"""Upload all local Vertical Frontier PNG/GLB assets to Roblox Open Cloud.

- PNGs are uploaded as Image assets and deduplicated by SHA-256.
- Nautilus GLBs are uploaded as Model packages.
- Operation IDs are polled; completed IDs are saved for resumable runs.
- No Roblox IDs are typed manually. The script generates UploadedAssetIds.lua.
"""
from __future__ import annotations
import argparse, concurrent.futures, hashlib, json, mimetypes, os, re, sys, threading, time, zipfile, shutil
from pathlib import Path, PurePosixPath
from typing import Any
import requests

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Assets"
ARCHIVE_CACHE = ASSETS / ".archive_cache"
STATE_DIR = ROOT / "data"
STATE_PATH = STATE_DIR / "upload_state.json"
JSON_OUT = STATE_DIR / "roblox_asset_ids.json"
LUA_OUT = ROOT / "src" / "shared" / "UploadedAssetIds.lua"
API = "https://apis.roblox.com/assets/v1"
MAX_BYTES = 20 * 1024 * 1024
LOCK = threading.Lock()
PRINT_LOCK = threading.Lock()

CATEGORY_DIRS = {
    "Blocks": ("Textures/Blocks", "Blocks"),
    "Items": ("Textures/Items", "Items"),
    "ItemIcons": ("Textures/ItemIcons", "ItemIcons"),
    "UI": ("Textures/UI", "UI"),
    "Particles": ("Textures/Particles", "Particles"),
    "Entities": ("Textures/Entities", "Entities"),
    "Models": ("Textures/Models", "Models"),
}


def load_env_file(path: Path) -> None:
    if not path.exists(): return
    for raw in path.read_text(encoding="utf-8-sig").splitlines():
        line=raw.strip()
        if not line or line.startswith("#") or "=" not in line: continue
        key,value=line.split("=",1)
        key=key.strip(); value=value.strip().strip('"').strip("'")
        if key and key not in os.environ: os.environ[key]=value


def get_config() -> tuple[str,str,str,str]:
    load_env_file(ROOT/".env")
    api_key=os.getenv("ROBLOX_API_KEY","").strip()
    creator_type=os.getenv("ROBLOX_CREATOR_TYPE","user").strip().lower()
    creator_id=os.getenv("ROBLOX_CREATOR_ID","").strip()
    workers=os.getenv("UPLOAD_WORKERS","2").strip()
    if not api_key or not creator_id:
        raise SystemExit("Missing ROBLOX_API_KEY or ROBLOX_CREATOR_ID. Copy .env.example to .env and fill it in.")
    if creator_type not in ("user","group"):
        raise SystemExit("ROBLOX_CREATOR_TYPE must be user or group.")
    if not creator_id.isdigit():
        raise SystemExit("ROBLOX_CREATOR_ID must be numeric.")
    return api_key, creator_type, creator_id, workers


def sha256(path: Path) -> str:
    h=hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda:f.read(1024*1024),b""): h.update(chunk)
    return h.hexdigest()


def load_state() -> dict[str,Any]:
    STATE_DIR.mkdir(parents=True,exist_ok=True)
    if STATE_PATH.exists():
        try: return json.loads(STATE_PATH.read_text(encoding="utf-8"))
        except Exception: pass
    return {"images_by_hash":{},"models_by_hash":{},"failed":{},"creator_id":None,"creator_type":None}


def write_state_file(state:dict[str,Any]) -> None:
    STATE_DIR.mkdir(parents=True,exist_ok=True)
    tmp=STATE_PATH.with_suffix(".tmp")
    tmp.write_text(json.dumps(state,ensure_ascii=False,indent=2),encoding="utf-8")
    tmp.replace(STATE_PATH)


def save_state(state:dict[str,Any]) -> None:
    with LOCK:
        write_state_file(state)


def validate_png(path: Path) -> None:
    size = path.stat().st_size
    if size > MAX_BYTES:
        raise RuntimeError(f"{path} is {size/1024/1024:.2f} MB; Roblox Assets API limit is 20 MB per file")
    with path.open("rb") as handle:
        header = handle.read(24)
    if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n":
        raise RuntimeError(f"{path} is not a valid PNG file")
    width = int.from_bytes(header[16:20], "big")
    height = int.from_bytes(header[20:24], "big")
    if width <= 0 or height <= 0 or width >= 8000 or height >= 8000:
        raise RuntimeError(f"{path} is {width}x{height}; Roblox Image uploads must be smaller than 8000x8000")


def validate_glb(path: Path) -> None:
    size = path.stat().st_size
    if size > MAX_BYTES:
        raise RuntimeError(f"{path} is {size/1024/1024:.2f} MB; Roblox Assets API limit is 20 MB per file")
    with path.open("rb") as handle:
        header = handle.read(12)
    if len(header) != 12 or header[:4] != b"glTF":
        raise RuntimeError(f"{path} is not a binary glTF (GLB) file")
    version = int.from_bytes(header[4:8], "little")
    declared_length = int.from_bytes(header[8:12], "little")
    if version != 2 or declared_length != size:
        raise RuntimeError(f"{path} has an invalid GLB 2.0 header or length")


def extract_asset_archives() -> None:
    """Safely extract every user-supplied ZIP under Assets into an ignored cache.

    This supports GitHub uploads where a whole asset directory had to be wrapped
    in one ZIP. Existing direct Assets/Textures and Assets/Models folders still
    work; multiple later ZIPs are merged by scanning every extracted root.
    """
    if not ASSETS.exists():
        return
    ARCHIVE_CACHE.mkdir(parents=True, exist_ok=True)
    for archive in sorted(ASSETS.rglob("*.zip")):
        if ARCHIVE_CACHE in archive.parents:
            continue
        digest = sha256(archive)
        target = ARCHIVE_CACHE / archive.stem
        marker = target / ".archive.sha256"
        if marker.exists() and marker.read_text(encoding="utf-8").strip() == digest:
            continue
        if target.exists():
            shutil.rmtree(target)
        target.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(archive) as zf:
            for info in zf.infolist():
                if info.is_dir():
                    continue
                relative = PurePosixPath(info.filename)
                if relative.is_absolute() or ".." in relative.parts:
                    raise RuntimeError(f"Unsafe path inside asset archive {archive.name}: {info.filename}")
                if "__MACOSX" in relative.parts or not relative.parts:
                    continue
                destination = target.joinpath(*relative.parts)
                destination.parent.mkdir(parents=True, exist_ok=True)
                with zf.open(info) as source, destination.open("wb") as output:
                    shutil.copyfileobj(source, output)
        marker.write_text(digest + "\n", encoding="utf-8")
        print(f"[archive] extracted {archive.relative_to(ROOT)} -> {target.relative_to(ROOT)}")


def discover_images() -> list[dict[str,Any]]:
    by_hash: dict[str,dict[str,Any]]={}
    alias_hash: dict[tuple[str,str],str]={}
    for path in sorted(p for p in ASSETS.rglob("*") if p.is_file() and p.suffix.lower()==".png"):
        relative="/"+path.relative_to(ASSETS).as_posix()+"/"
        if "/.archive_cache/" in relative and "/Textures/" not in relative:
            continue
        group_match=None
        for group,(folder,table) in CATEGORY_DIRS.items():
            if f"/{folder}/" in relative:
                group_match=(group,table)
                break
        if group_match:
            _,table=group_match
            validate_png(path)
            digest=sha256(path)
            alias=(table,path.stem)
            previous=alias_hash.get(alias)
            if previous is not None and previous != digest:
                raise RuntimeError(f"Two different images map to the same runtime key {table}.{path.stem}: hash conflict")
            alias_hash[alias]=digest
            row=by_hash.setdefault(digest,{"path":path,"sha256":digest,"aliases":[]})
            if alias not in row["aliases"]: row["aliases"].append(alias)
    for path in sorted(p for p in ASSETS.rglob("*.png") if "/Textures/Fonts/" in ("/"+p.relative_to(ASSETS).as_posix()+"/")):
            validate_png(path)
            digest=sha256(path)
            row=by_hash.setdefault(digest,{"path":path,"sha256":digest,"aliases":[]})
            row["aliases"].append(("UI","font_"+path.stem))
            if path.stem in {"ascii","accented","ascii_sga","asciillager","nonlatin_european"}:
                alias=("UI",path.stem)
                previous=alias_hash.get(alias)
                if previous is not None and previous != digest:
                    raise RuntimeError(f"Font atlas conflicts with another UI key {path.stem}")
                alias_hash[alias]=digest
                row["aliases"].append(alias)
    return list(by_hash.values())


def discover_models() -> list[dict[str,Any]]:
    by_hash: dict[str,dict[str,Any]]={}
    for path in sorted(p for p in ASSETS.rglob("*.glb") if "/Models/Nautilus/" in ("/"+p.relative_to(ASSETS).as_posix()+"/")):
            validate_glb(path)
            digest=sha256(path)
            row=by_hash.setdefault(digest,{"path":path,"sha256":digest,"model_ids":[]})
            row["model_ids"].append(path.stem)
    return list(by_hash.values())


def request_with_retry(method:str,url:str,*,headers:dict[str,str],max_attempts:int=8,**kwargs):
    delay=1.0
    for attempt in range(1,max_attempts+1):
        # Multipart upload retries must rewind file handles before rebuilding the body.
        for part in (kwargs.get("files") or {}).values():
            if isinstance(part, tuple) and len(part) >= 2 and hasattr(part[1], "seek"):
                part[1].seek(0)
        try:
            response=requests.request(method,url,headers=headers,timeout=(30,180),**kwargs)
        except requests.RequestException as exc:
            if attempt==max_attempts: raise
            with PRINT_LOCK: print(f"[network retry] {exc}; waiting {delay:.1f}s",flush=True)
            time.sleep(delay); delay=min(delay*2,30); continue
        if response.status_code == 429:
            wait=response.headers.get("Retry-After") or response.headers.get("x-ratelimit-reset")
            try: wait=float(wait) if wait else delay
            except ValueError: wait=delay
            with PRINT_LOCK: print(f"[rate limit] waiting {wait:.1f}s",flush=True)
            time.sleep(max(1.0,wait)); delay=min(delay*2,30); continue
        if response.status_code >= 500:
            if attempt==max_attempts: response.raise_for_status()
            time.sleep(delay); delay=min(delay*2,30); continue
        return response
    raise RuntimeError(f"Retries exhausted for {url}")


class AssetOperationFailed(RuntimeError):
    """The Open Cloud operation has completed unsuccessfully; safe to retry as a new upload."""


def poll_operation(op_path:str,api_key:str) -> dict[str,Any]:
    op_url=API+"/"+op_path.lstrip("/")
    delay=1.0
    for _ in range(180):
        op=request_with_retry("GET",op_url,headers={"x-api-key":api_key})
        if op.status_code==404:
            raise AssetOperationFailed(f"Open Cloud operation was not found: {op_path}")
        if not op.ok:
            raise RuntimeError(f"Get Operation HTTP {op.status_code}: {op.text[:1200]}")
        status=op.json()
        if status.get("done"):
            if status.get("error"):
                raise AssetOperationFailed("Asset operation failed: "+json.dumps(status["error"],ensure_ascii=False))
            result=status.get("response") or {}
            if not result.get("assetId"):
                raise AssetOperationFailed("Completed operation did not return assetId: "+json.dumps(status,ensure_ascii=False)[:1200])
            return result
        time.sleep(delay)
        delay=min(delay*1.35,8.0)
    raise TimeoutError(f"Timed out waiting for {op_path}; the operation path is saved and will be polled on the next run")


def upload_and_wait(path:Path,asset_type:str,display_name:str,description:str,api_key:str,creator_type:str,creator_id:str,on_operation=None) -> dict[str,Any]:
    size=path.stat().st_size
    if size>MAX_BYTES:
        raise RuntimeError(f"{path.name} is {size/1024/1024:.2f} MB; API limit is 20 MB per file")
    creator={"userId":creator_id} if creator_type=="user" else {"groupId":creator_id}
    payload={"assetType":asset_type,"displayName":display_name[:50],"description":description[:1000],"creationContext":{"creator":creator}}
    mime="image/png" if asset_type=="Image" else "model/gltf-binary"
    headers={"x-api-key":api_key}
    with path.open("rb") as handle:
        response=request_with_retry("POST",API+"/assets",headers=headers,
            data={"request":json.dumps(payload,separators=(",",":"))},
            files={"fileContent":(path.name,handle,mime)})
    if not response.ok:
        raise RuntimeError(f"Create Asset HTTP {response.status_code}: {response.text[:1200]}")
    data=response.json()
    op_path=data.get("path","")
    if not op_path:
        if data.get("assetId"):
            return data
        raise RuntimeError(f"Create Asset response has no operation path: {data}")
    # Persist the operation before polling. A crash/timeout can then resume without creating a duplicate.
    if on_operation:
        on_operation(op_path)
    return poll_operation(op_path,api_key)


def lua_string(s:str)->str:
    return '"'+s.replace('\\','\\\\').replace('"','\\"').replace('\n','\\n')+'"'


def write_outputs(state:dict[str,Any], images:list[dict[str,Any]], models:list[dict[str,Any]]) -> None:
    JSON_OUT.parent.mkdir(parents=True,exist_ok=True)
    LUA_OUT.parent.mkdir(parents=True,exist_ok=True)
    textures={"Blocks":{},"Items":{},"ItemIcons":{},"UI":{},"Particles":{},"Entities":{},"Models":{}}
    models_table={"Nautilus":{}}
    for row in images:
        info=state["images_by_hash"].get(row["sha256"])
        if not info or not info.get("assetId"): continue
        uri="rbxassetid://"+str(info["assetId"])
        for table,key in row["aliases"]: textures.setdefault(table,{})[key]=uri
    for row in models:
        info=state["models_by_hash"].get(row["sha256"])
        if info and info.get("assetId"):
            for model_id in row["model_ids"]:
                models_table["Nautilus"][model_id]=int(info["assetId"])
    result={"Textures":textures,"Models":models_table}
    JSON_OUT.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf-8")
    lines=["-- Generated by tools/upload_assets.py. Do not edit by hand.","return {","    Textures = {"]
    for group in sorted(textures):
        lines.append(f"        {group} = {{")
        for key,value in sorted(textures[group].items()): lines.append(f"            [{lua_string(key)}] = {lua_string(value)},")
        lines.append("        },")
    lines.extend(["    },","    Models = {","        Nautilus = {"])
    for key,value in sorted(models_table["Nautilus"].items()): lines.append(f"            [{lua_string(key)}] = {value},")
    lines.extend(["        },","    },","}"])
    LUA_OUT.write_text("\n".join(lines)+"\n",encoding="utf-8")


def main() -> int:
    parser=argparse.ArgumentParser(description="Upload PNG + Nautilus GLB assets and generate Roblox IDs automatically.")
    parser.add_argument("--upload",action="store_true",help="Actually upload. Without this flag the tool only scans and prints a dry run.")
    parser.add_argument("--workers",type=int,default=None,help="Parallel uploads; default comes from UPLOAD_WORKERS (2).")
    args=parser.parse_args()
    extract_asset_archives()
    images=discover_images(); models=discover_models()
    model_aliases=sum(len(row["model_ids"]) for row in models)
    print(f"Found {len(images)} unique PNG contents and {len(models)} unique Nautilus GLB contents ({model_aliases} model IDs).")
    if not images and not models:
        print("No assets found. Copy PNG/GLB files into the Assets folders listed in ASSETS_AUTOMATION_RU.md.")
        return 2
    if not args.upload:
        print("DRY RUN — no uploads were made. Run with --upload after configuring .env.")
        return 0
    api_key,creator_type,creator_id,workers_env=get_config()
    workers=max(1,args.workers or int(workers_env or "2"))
    state=load_state()
    if state.get("creator_id") not in (None,creator_id) or state.get("creator_type") not in (None,creator_type):
        raise SystemExit("Upload state was created for a different creator. Move data/upload_state.json aside before switching user/group.")
    state["creator_id"]=creator_id; state["creator_type"]=creator_type; save_state(state)

    tasks=[]
    for row in images:
        existing=state["images_by_hash"].get(row["sha256"])
        if not existing or not existing.get("assetId"): tasks.append(("Image",row))
    for row in models:
        existing=state["models_by_hash"].get(row["sha256"])
        if not existing or not existing.get("assetId"): tasks.append(("Model",row))
    print(f"Remaining uploads: {len(tasks)} (images are content-deduplicated). Workers: {workers}")
    counter=0; total=len(tasks); errors=[]

    def do_one(task):
        nonlocal counter
        kind,row=task; path=row["path"]; digest=row["sha256"]
        display_stem=path.stem
        if kind=="Model": display_stem=row["model_ids"][0]
        name=("VF Texture " if kind=="Image" else "VF Nautilus ")+display_stem
        description="Vertical Frontier project asset. Source attribution and licenses are included in the project archive."
        state_key="images_by_hash" if kind=="Image" else "models_by_hash"
        try:
            existing=state.get(state_key,{}).get(digest,{})
            pending_path=existing.get("operationPath")
            if pending_path:
                result=poll_operation(pending_path,api_key)
            else:
                def remember_operation(op_path):
                    with LOCK:
                        state.setdefault(state_key,{})[digest]={"operationPath":op_path,"assetType":kind,"fileName":path.name}
                        write_state_file(state)
                result=upload_and_wait(path,kind,name,description,api_key,creator_type,creator_id,remember_operation)
            record={"assetId":str(result["assetId"]),"assetType":kind,"moderationState":(result.get("moderationResult") or {}).get("moderationState","Unknown"),"displayName":result.get("displayName",name)}
            with LOCK:
                state[state_key][digest]=record
                state["failed"].pop(str(path.relative_to(ROOT)),None)
                write_state_file(state)
                counter+=1
                done=counter
            with PRINT_LOCK: print(f"[{done}/{total}] {kind}: {path.name} -> {record['assetId']} ({record['moderationState']})",flush=True)
        except Exception as exc:
            with LOCK:
                if isinstance(exc,AssetOperationFailed):
                    # A terminally failed operation has no usable asset ID; allow a clean re-upload next run.
                    state.setdefault(state_key,{}).pop(digest,None)
                state.setdefault("failed",{})[str(path.relative_to(ROOT))]=str(exc)
                write_state_file(state)
            with PRINT_LOCK: print(f"[FAILED] {path}: {exc}",flush=True)
            errors.append((path,str(exc)))

    if tasks:
        with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
            list(pool.map(do_one,tasks))
    write_outputs(state,images,models)
    uploaded_images=len(state.get("images_by_hash",{})); uploaded_models=len(state.get("models_by_hash",{}))
    pending=sum(1 for v in state.get("images_by_hash",{}).values() if v.get("moderationState") not in ("Approved","Unknown"))
    pending+=sum(1 for v in state.get("models_by_hash",{}).values() if v.get("moderationState") not in ("Approved","Unknown"))
    print(f"\nGenerated: {LUA_OUT.relative_to(ROOT)}")
    print(f"IDs saved: {JSON_OUT.relative_to(ROOT)}")
    print(f"Uploaded image contents: {uploaded_images}; model contents: {uploaded_models}; failed this run: {len(errors)}; not-approved/pending: {pending}")
    if errors: print("Rerun the same command after resolving errors; completed uploads are skipped.")
    return 1 if errors else 0

if __name__=="__main__":
    raise SystemExit(main())
