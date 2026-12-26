#!/usr/bin/env python3
"""Offline preflight for the Rojo/Open Cloud scaffold; no Roblox login/network needed."""
from __future__ import annotations
import json, re, struct, sys, xml.etree.ElementTree as ET
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"tools"))
try:
    from upload_assets import extract_asset_archives
    extract_asset_archives()
except Exception as exc:
    print(f"WARNING: could not extract asset archives: {exc}")
errors=[]; warnings=[]; infos=[]; stats={}
def check(condition,message):
    if not condition: errors.append(message)
def source(node):
    item=node.find('./Properties/ProtectedString[@name="Source"]')
    return (item.text or "") if item is not None else None
def name(node):
    item=node.find('./Properties/string[@name="Name"]')
    return item.text if item is not None else ""
def child(node,wanted):
    return next((x for x in node.findall('./Item') if name(x)==wanted),None)
required=[
 'default.project.json','rokit.toml','VerticalFrontier.rbxlx',
 'src/shared/Config.lua','src/shared/AssetManifest.lua','src/shared/UploadedAssetIds.lua',
 'src/server/Main/init.server.lua','src/server/Main/Services/AssetResolver.lua',
 'src/server/Main/Services/WorldGenerator.lua','src/server/Main/Services/WorldService.lua',
 'src/client/FrontierClient.client.lua','tools/upload_assets.py','docs/ASSETS_AUTOMATION_RU.md'
]
for rel in required: check((ROOT/rel).is_file(),f'Missing required file: {rel}')
try:
    project=json.loads((ROOT/'default.project.json').read_text(encoding='utf-8'))
    check(project.get('tree',{}).get('ServerScriptService',{}).get('$path')=='src/server','Rojo mapping for ServerScriptService invalid')
    tree=ET.parse(ROOT/'VerticalFrontier.rbxlx').getroot(); items=list(tree.iter('Item'))
    services={x.attrib.get('class'):x for x in items if x.attrib.get('class') in ('ReplicatedStorage','ServerScriptService','StarterPlayer')}
    rep=services.get('ReplicatedStorage'); server=services.get('ServerScriptService'); starter=services.get('StarterPlayer')
    check(rep is not None,'Place has no ReplicatedStorage')
    check(server is not None,'Place has no ServerScriptService')
    check(starter is not None,'Place has no StarterPlayer')
    if rep is not None:
        shared=child(rep,'Shared'); check(shared is not None,'ReplicatedStorage.Shared missing')
        if shared is not None:
            for f in (ROOT/'src/shared').glob('*.lua'):
                n=child(shared,f.stem); check(n is not None,f'Place missing shared module {f.name}')
                if n is not None: check(source(n)==f.read_text(encoding='utf-8'),f'Embedded shared source is stale: {f.name}')
        al=child(rep,'AssetLibrary'); check(al is not None,'ReplicatedStorage.AssetLibrary missing')
        if al is not None:
            models=child(al,'Models'); check(models is not None,'AssetLibrary.Models missing')
            if models is not None: check(child(models,'Nautilus') is not None,'AssetLibrary.Models.Nautilus missing')
    if server is not None:
        main=child(server,'Main'); check(main is not None,'ServerScriptService.Main missing')
        if main is not None:
            check(source(main)==(ROOT/'src/server/Main/init.server.lua').read_text(encoding='utf-8'),'Embedded Main script is stale')
            folder=child(main,'Services'); check(folder is not None,'Main.Services missing')
            if folder is not None:
                for f in (ROOT/'src/server/Main/Services').glob('*.lua'):
                    n=child(folder,f.stem); check(n is not None,f'Place missing service module {f.name}')
                    if n is not None: check(source(n)==f.read_text(encoding='utf-8'),f'Embedded service source is stale: {f.name}')
    if starter is not None:
        scripts=child(starter,'StarterPlayerScripts'); check(scripts is not None,'StarterPlayerScripts missing')
        if scripts is not None:
            c=child(scripts,'FrontierClient')
            check(c is not None,'FrontierClient LocalScript missing')
            if c is not None: check(source(c)==(ROOT/'src/client/FrontierClient.client.lua').read_text(encoding='utf-8'),'Embedded client source is stale')
    stats['place_instances']=len(items)
except Exception as exc: errors.append('Place/JSON parse failed: '+str(exc))
# Asset folders intentionally remain empty until user copies the previous build's files.
asset_folders=[
 'Assets/Models/Nautilus','Assets/Textures/Blocks','Assets/Textures/Items','Assets/Textures/ItemIcons',
 'Assets/Textures/UI','Assets/Textures/Fonts','Assets/Textures/Particles','Assets/Textures/Entities']
def locate_asset_folder(rel):
    direct=ROOT/rel
    if direct.is_dir(): return direct
    suffix=rel.removeprefix("Assets/").replace("\\\\","/")
    cache=ROOT/"Assets"/".archive_cache"
    if cache.exists():
        for candidate in cache.rglob(Path(suffix).name):
            if candidate.is_dir() and candidate.as_posix().endswith(suffix):
                return candidate
    return None
for rel in asset_folders:
    check(locate_asset_folder(rel) is not None,f'Missing asset folder (direct or inside ZIP): {rel}')
model_root=locate_asset_folder('Assets/Models/Nautilus')
texture_root=locate_asset_folder('Assets/Textures')
models=list(model_root.glob('*.glb')) if model_root else []
pngs=list(texture_root.rglob('*.png')) if texture_root else []
stats['glb_models_present']=len(models); stats['png_files_present']=len(pngs)
if not models or not pngs: infos.append('Copy source PNG/GLB files or add an asset ZIP under Assets/; the validator also scans extracted archive contents.')
# Check GLB headers when user has copied models.
for p in models:
    try:
        data=p.read_bytes()
        if len(data)<20: raise ValueError('file too small')
        magic,version,length=struct.unpack_from('<4sII',data,0)
        if magic!=b'glTF' or version!=2 or length!=len(data): raise ValueError('invalid GLB header/length')
    except Exception as exc: errors.append(f'Invalid GLB {p.name}: {exc}')
# Uploaded manifest should contain only literal generated ids; initial empty maps are valid.
module=(ROOT/'src/shared/UploadedAssetIds.lua').read_text(encoding='utf-8')
check('return {' in module and 'Textures' in module and 'Models' in module,'UploadedAssetIds module malformed')
print('Vertical Frontier preflight')
for key,value in stats.items(): print(f'  {key}: {value}')
for info in infos: print('INFO:',info)
for warning in warnings: print('WARNING:',warning)
for error in errors: print('ERROR:',error)
print(f'Result: {len(errors)} errors, {len(warnings)} warnings')
sys.exit(1 if errors else 0)
