import json, struct, sys, os
import numpy as np

SKEL = "/tmp/v5/assets/characters/knight_manny.glb"
OUT_DIR = "/tmp/v5/heroes"

def read_glb(path):
    d = open(path, "rb").read()
    magic, ver, length = struct.unpack("<III", d[:12])
    off = 12
    js = None
    bin_ = b""
    while off < length:
        clen, ctype = struct.unpack("<II", d[off:off + 8])
        chunk = d[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk)
        elif ctype == 0x004E4942:
            bin_ = chunk
        off += 8 + clen + ((4 - clen % 4) % 4)
    return js, bytearray(bin_)

def quat_to_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 0.0],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w), 0.0],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y), 0.0],
        [0.0, 0.0, 0.0, 1.0],
    ])

def local_matrix(n):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=np.float64).reshape(4, 4).T
    t = np.array(n.get("translation", [0, 0, 0]), dtype=np.float64)
    r = np.array(n.get("rotation", [0, 0, 0, 1]), dtype=np.float64)
    s = np.array(n.get("scale", [1, 1, 1]), dtype=np.float64)
    m = quat_to_mat(r)
    m[:3, 0] *= s[0]; m[:3, 1] *= s[1]; m[:3, 2] *= s[2]
    m[:3, 3] = t
    return m

def world_matrices(js):
    nodes = js["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    cache = {}
    def world(i):
        if i in cache:
            return cache[i]
        m = local_matrix(nodes[i])
        if i in parent:
            m = world(parent[i]) @ m
        cache[i] = m
        return m
    for i in range(len(nodes)):
        world(i)
    return cache

def read_accessor(js, bin_, idx):
    acc = js["accessors"][idx]
    bv = js["bufferViews"][acc["bufferView"]]
    ncomp = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
    dt = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[acc["componentType"]]
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"] * ncomp
    stride = bv.get("byteStride", 0)
    if stride and stride != ncomp * np.dtype(dt).itemsize:
        out = np.zeros((acc["count"], ncomp), dtype=dt)
        step = stride
        for k in range(acc["count"]):
            out[k] = np.frombuffer(bin_, dtype=dt, count=ncomp, offset=start + k * step)
        return out
    arr = np.frombuffer(bytes(bin_[start:start + count * np.dtype(dt).itemsize]), dtype=dt)
    return arr.reshape(acc["count"], ncomp)

def build(hero_path, out_name, drop_by=0.0, scale=None):
    hj, hb = read_glb(hero_path)
    sj, sb = read_glb(SKEL)
    skin0 = sj["skins"][0]
    joints = skin0["joints"]
    jnames = [sj["nodes"][i].get("name", "") for i in joints]
    sworld = world_matrices(sj)

    # bone segments: head = joint world origin, tail = first child joint world origin
    seg = []
    for j in joints:
        head = sworld[j][:3, 3]
        kids = [c for c in sj["nodes"][j].get("children", []) if c in joints]
        if kids:
            tail = sworld[kids[0]][:3, 3]
        else:
            tail = head + np.array([0.0, 0.08, 0.0])
        seg.append((head, tail))
    seg = np.array(seg)
    heads = seg[:, 0, :]
    print("[RIG] skeleton height = %.3f .. %.3f" % (heads[:, 1].min(), heads[:, 1].max()))

    # hero geometry: all POSITION accessors
    prims = []
    for mi, m in enumerate(hj["meshes"]):
        for p in m["primitives"]:
            prims.append(p)
    verts = []
    for p in prims:
        pos = read_accessor(hj, hb, p["attributes"]["POSITION"]).astype(np.float64)
        verts.append(pos)
    allv = np.vstack(verts)
    hmin, hmax = allv.min(axis=0), allv.max(axis=0)
    print("[RIG] hero bbox y %.3f..%.3f  x %.3f..%.3f  z %.3f..%.3f" % (
        hmin[1], hmax[1], hmin[0], hmax[0], hmin[2], hmax[2]))

    # fit: hero feet to skeleton foot level, hero height to skeleton height
    foot_y = min(heads[[jnames.index(n) for n in ("LeftFoot", "RightFoot") if n in jnames], 1])
    skel_h = heads[:, 1].max() - foot_y
    hero_h = hmax[1] - hmin[1]
    k = (skel_h / hero_h) if scale is None else scale
    print("[RIG] foot bone y=%.3f skeleton_height=%.3f hero_height=%.3f scale=%.4f" % (foot_y, skel_h, hero_h, k))

    def to_skel_space(v):
        out = v * k
        out[:, 1] += foot_y - hmin[1] * k - drop_by
        cx = (hmin[0] + hmax[0]) * 0.5 * k
        cz = (hmin[2] + hmax[2]) * 0.5 * k
        out[:, 0] -= cx
        out[:, 2] -= cz
        return out

    # nearest bone segment per vertex -> rigid weight 1.0
    jw = np.zeros((allv.shape[0], 4), dtype=np.uint16)
    _allbone = os.environ.get("ALLBONE", "")
    _comp = os.environ.get("COMPONENT", "") != ""
    ww = np.zeros((allv.shape[0], 4), dtype=np.float32)
    cursor = 0
    if _comp:
        ## Rigid armour is made of separate shells: assign a whole shell to one bone so it can never
        ## tear. Union-find over the index buffer, then nearest bone segment for each shell centroid.
        idx_all = []
        for p in prims:
            if "indices" in p:
                idx_all.append(read_accessor(hj, hb, p["indices"]).astype(np.int64).ravel())
            else:
                idx_all.append(np.arange(read_accessor(hj, hb, p["attributes"]["POSITION"]).shape[0], dtype=np.int64))
        parent = list(range(allv.shape[0]))
        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a
        for tri in idx_all:
            for k in range(0, len(tri) - 2, 3):
                a, b, c = int(tri[k]), int(tri[k + 1]), int(tri[k + 2])
                ra, rb, rc = find(a), find(b), find(c)
                if ra != rb:
                    parent[rb] = ra
                if ra != rc:
                    parent[rc] = ra
        roots = np.array([find(i) for i in range(allv.shape[0])])
        comps = {}
        for i, r in enumerate(roots):
            comps.setdefault(int(r), []).append(i)
        print("[RIG] connected shells = %d" % len(comps))
        for r, ids in comps.items():
            ids = np.array(ids)
            cen = allv[ids].mean(axis=0)
            c = to_skel_space(cen.reshape(1, 3))[0]
            a2 = seg[:, 0, :]
            b2 = seg[:, 1, :]
            ab = b2 - a2
            ap = c[None, :] - a2
            den = (ab * ab).sum(axis=1)
            den[den == 0] = 1e-9
            t = np.clip((ap * ab).sum(axis=1) / den, 0.0, 1.0)
            proj = a2 + ab * t[:, None]
            d = ((c[None, :] - proj) ** 2).sum(axis=1)
            near = int(d.argmin())
            jw[ids, 0] = near
            ww[ids, 0] = 1.0
    for pos in ([] if _comp else verts):
        p = to_skel_space(pos.copy())
        a = seg[:, 0, :][None, :, :]
        b = seg[:, 1, :][None, :, :]
        ab = b - a
        ap = p[:, None, :] - a
        denom = (ab * ab).sum(axis=2)
        denom[denom == 0] = 1e-9
        t = np.clip((ap * ab).sum(axis=2) / denom, 0.0, 1.0)
        proj = a + ab * t[:, :, None]
        d = ((p[:, None, :] - proj) ** 2).sum(axis=2)
        n = pos.shape[0]
        K = 4
        ## Gate the candidates so a vertex can never be pulled by a bone on the other side of the
        ## body or far above/below it: that is what welded the two legs into one column.
        mid = (seg[:, 0, :] + seg[:, 1, :]) * 0.5
        bad = np.zeros_like(d, dtype=bool)
        for bi in range(mid.shape[0]):
            if abs(mid[bi, 0]) > 0.07:
                side_ok = (np.sign(p[:, 0]) == np.sign(mid[bi, 0]))
                bad[:, bi] |= ~side_ok
            bad[:, bi] |= (np.abs(p[:, 1] - mid[bi, 1]) > 0.55)
        d = np.where(bad, d * 50.0, d)
        order = np.argsort(d, axis=1)[:, :K]
        dd = np.take_along_axis(d, order, axis=1)
        wts = 1.0 / (dd + 1e-6)
        wts /= wts.sum(axis=1, keepdims=True)
        jw[cursor:cursor + n, :] = order.astype(np.uint16)
        ww[cursor:cursor + n, :] = wts.astype(np.float32)
        cursor += n
    if _allbone != "":
        jw[:, 0] = int(_allbone)
        print("[RIG] ALLBONE override -> joint", _allbone)
    print("[RIG] weighted %d verts over %d bones" % (cursor, len(joints)))

    # ---- build output gltf: hero json + skeleton nodes + skin
    out = json.loads(json.dumps(hj))
    base_nodes = len(out["nodes"])
    joint_nodes = []
    for j in joints:
        n = json.loads(json.dumps(sj["nodes"][j]))
        n.pop("children", None)
        n.pop("skin", None)
        n.pop("mesh", None)
        joint_nodes.append(n)
    # a joint whose parent is outside the joint set must absorb that ancestor's transform
    sj_parent = {}
    for pi, pn in enumerate(sj["nodes"]):
        for c in pn.get("children", []):
            sj_parent[c] = pi
    for i, j in enumerate(joints):
        par = sj_parent.get(j)
        if par is not None and par not in joints:
            anc = sworld[par]
            loc = local_matrix(sj["nodes"][j])
            m = anc @ loc
            joint_nodes[i].pop("translation", None)
            joint_nodes[i].pop("rotation", None)
            joint_nodes[i].pop("scale", None)
            joint_nodes[i]["matrix"] = [float(x) for x in m.T.reshape(16)]
    # re-link hierarchy inside the joint set
    idx_of = {j: base_nodes + i for i, j in enumerate(joints)}
    for i, j in enumerate(joints):
        kids = [idx_of[c] for c in sj["nodes"][j].get("children", []) if c in idx_of]
        if kids:
            joint_nodes[i]["children"] = kids
    out["nodes"].extend(joint_nodes)

    # mesh node gets the skin
    mesh_nodes = [i for i, n in enumerate(out["nodes"]) if "mesh" in n and i < base_nodes]
    for i in mesh_nodes:
        out["nodes"][i]["skin"] = 0

    # buffers
    bin_ = bytearray(hb)
    def pad():
        while len(bin_) % 4:
            bin_.append(0)
    bvs = out.setdefault("bufferViews", [])
    accs = out.setdefault("accessors", [])

    def add_accessor(arr, comp, typ, target=None, minmax=False):
        pad()
        off = len(bin_)
        raw = arr.tobytes()
        bin_.extend(raw)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw)}
        if target:
            bv["target"] = target
        bvs.append(bv)
        a = {"bufferView": len(bvs) - 1, "componentType": comp, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            a["min"] = [float(x) for x in arr.min(axis=0)]
            a["max"] = [float(x) for x in arr.max(axis=0)]
        accs.append(a)
        return len(accs) - 1

    ## bake the fit into the geometry (knight_manny's own mesh node is identity, so mirror that)
    outp = out["meshes"][0]["primitives"] if len(out["meshes"]) == 1 else [pp for m in out["meshes"] for pp in m["primitives"]]
    for pos, p in zip(verts, outp):
        moved = to_skel_space(pos.copy())
        pidx = add_accessor(moved.astype(np.float32), 5126, "VEC3", 34962, minmax=True)
        p["attributes"]["POSITION"] = pidx
    jidx = add_accessor(jw, 5123, "VEC4", 34962)
    widx = add_accessor(ww, 5126, "VEC4", 34962)
    for p in out["meshes"][0]["primitives"] if len(out["meshes"]) == 1 else [pp for m in out["meshes"] for pp in m["primitives"]]:
        p["attributes"]["JOINTS_0"] = jidx
        p["attributes"]["WEIGHTS_0"] = widx

    cx0 = (hmin[0] + hmax[0]) * 0.5 * k
    cz0 = (hmin[2] + hmax[2]) * 0.5 * k
    ty0 = foot_y - hmin[1] * k - drop_by
    M = np.array([[k, 0, 0, -cx0],
                  [0, k, 0, ty0],
                  [0, 0, k, -cz0],
                  [0, 0, 0, 1.0]], dtype=np.float64)
    for i in mesh_nodes:
        out["nodes"][i].pop("matrix", None)
        out["nodes"][i].pop("translation", None)
        out["nodes"][i].pop("rotation", None)
        out["nodes"][i].pop("scale", None)

    ## Use knight_manny's own inverse bind matrices verbatim: the joint nodes are exact copies of its
    ## skeleton, so its IBMs are correct by construction and there is nothing to recompute.
    src_ibm = sj["accessors"][skin0["inverseBindMatrices"]]
    src_bv = sj["bufferViews"][src_ibm["bufferView"]]
    s0 = src_bv.get("byteOffset", 0) + src_ibm.get("byteOffset", 0)
    raw = bytes(sb[s0:s0 + src_ibm["count"] * 64])
    pad()
    off0 = len(bin_)
    bin_.extend(raw)
    bvs.append({"buffer": 0, "byteOffset": off0, "byteLength": len(raw)})
    accs.append({"bufferView": len(bvs) - 1, "componentType": 5126, "count": src_ibm["count"], "type": "MAT4"})
    ibm_idx = len(accs) - 1
    print("[RIG] copied %d inverse bind matrices from the source skeleton" % src_ibm["count"])

    for sc in out.get("scenes", []):
        if idx_of[joints[0]] not in sc["nodes"]:
            sc["nodes"].append(idx_of[joints[0]])
    out["skins"] = [{
        "joints": [idx_of[j] for j in joints],
        "inverseBindMatrices": ibm_idx,
        "skeleton": idx_of[joints[0]],
    }]
    out["buffers"] = [{"byteLength": len(bin_)}]
    while len(bin_) % 4:
        bin_.append(0)
    out["buffers"][0]["byteLength"] = len(bin_)

    js_bytes = json.dumps(out, separators=(",", ":")).encode()
    while len(js_bytes) % 4:
        js_bytes += b" "
    total = 12 + 8 + len(js_bytes) + 8 + len(bin_)
    with open(os.path.join(OUT_DIR, out_name), "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js_bytes), 0x4E4F534A))
        f.write(js_bytes)
        f.write(struct.pack("<II", len(bin_), 0x004E4942))
        f.write(bytes(bin_))
    print("[RIG] wrote %s nodes=%d skins=%d" % (out_name, len(out["nodes"]), len(out["skins"])))

if __name__ == "__main__":
    ## usage: python3 rigbuild.py <hero.glb> <out_name.glb> [drop_by]
    hero = sys.argv[1] if len(sys.argv) > 1 else "/tmp/v5/heroes/human-warrior-tpose.glb"
    name = sys.argv[2] if len(sys.argv) > 2 else "rigged_out.glb"
    drop = float(sys.argv[3]) if len(sys.argv) > 3 else 0.145
    build(hero, name, drop_by=drop)
