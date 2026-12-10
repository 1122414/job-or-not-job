"""Archive the original Lin Lan rig/body/suit fields without carrying textures into production."""
import hashlib
import json
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ORIGINAL = "8bb54a7e49bd9d29a95a43c8d3c420be92a6df970665fae036116fb067004144"
DEST = ROOT/"production/characters/cc0-2026-09-29/lin_lan-weight-reference.bin"


def extract(raw):
    if hashlib.sha256(raw).hexdigest()!=ORIGINAL:
        raise ValueError("Expected the original MakeHuman Lin Lan from commit 4a3374b")
    size=struct.unpack_from("<I",raw,12)[0]
    src=json.loads(raw[20:20+size])
    data=raw[28+size:]
    skin=src["skins"][0].copy()
    assert skin["joints"]==list(range(163))
    doc=dict(asset=src["asset"],nodes=src["nodes"][:163],skins=[skin],meshes=[],accessors=[],bufferViews=[])
    out=bytearray()
    def copy(index):
        acc=src["accessors"][index].copy()
        view=src["bufferViews"][acc["bufferView"]].copy()
        offset=view.get("byteOffset",0)
        out.extend(bytes(-len(out)%4))
        view["byteOffset"]=len(out)
        out.extend(data[offset:offset+view["byteLength"]])
        acc["bufferView"]=len(doc["bufferViews"])
        doc["bufferViews"].append(view)
        doc["accessors"].append(acc)
        return len(doc["accessors"])-1
    skin["inverseBindMatrices"]=copy(skin["inverseBindMatrices"])
    for mesh in src["meshes"]:
        if mesh["name"] in ("body","female_elegantsuit01"):
            a=mesh["primitives"][0]["attributes"]
            row=dict(name=mesh["name"],primitives=[dict(attributes={k:copy(a[k]) for k in ("POSITION","JOINTS_0","WEIGHTS_0")})])
            if "extras" in mesh:row["extras"]=mesh["extras"]
            doc["meshes"].append(row)
    out.extend(bytes(-len(out)%4));doc["buffers"]=[dict(byteLength=len(out))]
    meta=json.dumps(doc,separators=(",",":")).encode()
    meta+=b" "*(-len(meta)%4)
    return struct.pack("<4sII",b"glTF",2,28+len(meta)+len(out))+struct.pack("<I4s",len(meta),b"JSON")+meta+struct.pack("<I4s",len(out),b"BIN\0")+out


if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path,nargs="?",default=ROOT/"assets/characters/cast/lin_lan.glb")
    result=extract(parser.parse_args().source.read_bytes())
    if DEST.exists() and DEST.read_bytes()!=result: raise ValueError("Different reference already exists")
    DEST.write_bytes(result)
    print(DEST,len(result),hashlib.sha256(result).hexdigest())
