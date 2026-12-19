#!/usr/bin/env bash
set -euo pipefail
[[ -f "${1:-}" ]] || { echo "Usage: acll extract <bios_v120.bin | BIOS_Acer_*.zip>"; exit 1; }

for tool in 7z unzip python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Missing $tool — install 7zip unzip python" >&2
        exit 1
    fi
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
TOOLS="$WORK/tools"
mkdir -p "$TOOLS" "$WORK/unpacked" "$WORK/fw" "$WORK/fw2"

if ! python3 -m venv "$WORK/venv" >/dev/null 2>&1; then
    echo "Failed to create Python venv — install python3-venv (or python-virtualenv)." >&2
    exit 1
fi
"$WORK/venv/bin/pip" install -q --upgrade pip "biosutilities[pefile,lznt1]"

python3 - "$TOOLS" <<'PY'
import hashlib, io, json, sys, urllib.request, zipfile
tools = sys.argv[1]

def fetch(repo, tag, match_fn, expected_sha256):
    req = urllib.request.Request(
        f"https://api.github.com/repos/{repo}/releases/tags/{tag}",
        headers={"User-Agent": "acll"},
    )
    rel = json.loads(urllib.request.urlopen(req).read())
    assets = [a for a in rel["assets"] if match_fn(a["name"])]
    if not assets:
        raise RuntimeError(f"No matching asset in {repo}: {[a['name'] for a in rel['assets']]}")
    asset = assets[0]
    data = urllib.request.urlopen(
        urllib.request.Request(asset["browser_download_url"], headers={"User-Agent": "acll"})
    ).read()
    digest = hashlib.sha256(data).hexdigest()
    if digest != expected_sha256:
        raise RuntimeError(
            f"Checksum mismatch for {asset['name']}: expected {expected_sha256}, got {digest}"
        )
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        z.extractall(tools)

fetch(
    "LongSoft/UEFITool",
    "A78",
    lambda n: n == "UEFIExtract_NE_A78_x64_linux.zip",
    "c77cdfbffd5654e639da24af1500de061d2d5f6807736ea4407e65d136a874b6",
)
fetch(
    "LongSoft/IFRExtractor-RS",
    "v1.6.1",
    lambda n: n == "ifrextractor_1.6.1_linux.zip",
    "5a18e253e560270387657d0165f317d7319cf6296cd5e58b1f13074557514c57",
)
PY

UEFI_BIN="$(find "$TOOLS" -type f -iname "uefiextract*" | head -n1)"
IFR_BIN="$(find "$TOOLS" -type f -iname "ifrextractor*" | head -n1)"
chmod +x "$UEFI_BIN" "$IFR_BIN"

IN="$(realpath "$1")"
case "${IN,,}" in
    *.zip) 7z x -y "$IN" -o"$WORK/unpacked" >/dev/null ;;
    *)     cp "$IN" "$WORK/unpacked/" ;;
esac

"$WORK/venv/bin/python" - "$WORK/unpacked" "$WORK/fw" "$WORK/fw2" <<'PY'
import os, sys
from biosutilities.insyde_ifd_extract import InsydeIfdExtract

src_dir, fw1, fw2 = sys.argv[1:4]
def run_extract(inp, out):
    ex = InsydeIfdExtract(input_object=inp, extract_path=out)
    if ex.check_format():
        ex.parse_format()

for root, _, files in os.walk(src_dir):
    for f in files:
        if f.lower().endswith((".exe", ".bin", ".fd", ".rom")):
            run_extract(os.path.join(root, f), fw1)

for root, _, files in os.walk(fw1):
    for f in files:
        p = os.path.join(root, f)
        if os.path.getsize(p) > 4 * 1024 * 1024:
            run_extract(p, fw2)
PY

FW=""
for d in "$WORK/fw2" "$WORK/fw" "$WORK/unpacked"; do
    FW="$(find "$d" -type f -size +4M ! -iname "*.exe" -printf '%s %p\n' | sort -nr | head -n1 | cut -d' ' -f2- || true)"
    [[ -n "${FW:-}" && -f "$FW" ]] && break
done
[[ -n "${FW:-}" && -f "$FW" ]] || { echo "Could not extract >4MB BIOS image." >&2; exit 1; }

cp "$FW" "$WORK/fw.bin"
"$UEFI_BIN" "$WORK/fw.bin" >/dev/null 2>&1 || "$UEFI_BIN" "$WORK/fw.bin" dump >/dev/null 2>&1 || true

python3 - "$WORK/fw.bin" "$WORK/fw.bin.dump" "$UEFI_BIN" "$IFR_BIN" <<'PY'
import glob, os, re, subprocess, sys
fw, dump, uefi_bin, ifr_bin = sys.argv[1:5]
needle = "CpuSetup".encode("utf-16le")

def find_hits(d):
    res = []
    for root, _, files in os.walk(d):
        for f in files:
            if f == "body.bin":
                p = os.path.join(root, f)
                if needle in open(p, "rb").read():
                    res.append(p)
    return res

hits = find_hits(dump) if os.path.isdir(dump) else []
if not hits:
    raw = open(fw, "rb").read()
    pos = raw.find(b"_FVH")
    if pos >= 0x28:
        trimmed = fw + ".trimmed.bin"
        open(trimmed, "wb").write(raw[pos - 0x28:])
        subprocess.run([uefi_bin, trimmed], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        hits = find_hits(trimmed + ".dump")

if not hits:
    print("No CpuSetup IFR found.", file=sys.stderr)
    sys.exit(1)

for h in hits:
    subprocess.run([ifr_bin, h, "all"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    txts = glob.glob(os.path.join(glob.escape(os.path.dirname(h)), "*.ifr.txt"))
    if not txts:
        subprocess.run([ifr_bin, h], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        txts = glob.glob(os.path.join(glob.escape(os.path.dirname(h)), "*.ifr.txt"))
    for txt in txts:
        text = open(txt, errors="ignore").read()
        if "Loadline" not in text:
            continue
        lines = text.splitlines()
        cpu_ids = set()
        for l in lines:
            if 'Name: "CpuSetup"' in l and "VarStoreId:" in l:
                for tok in l.split(","):
                    if "VarStoreId:" in tok:
                        cpu_ids.add(tok.split(":")[-1].strip())
        print(f"CpuSetup VarStoreIds: {sorted(cpu_ids)}")
        form = ""
        for idx, l in enumerate(lines):
            if "FormId:" in l and "Title:" in l:
                form = l.strip()
            if ("AC Loadline" in l or "DC Loadline" in l) and any(re.search(rf"\bVarStoreId:\s*{re.escape(cid)}\b", l) for cid in cpu_ids):
                print(f"[{form}]\n  {l.strip()}")
                for k in range(idx + 1, min(idx + 4, len(lines))):
                    if "Default" in lines[k]:
                        print("   ", lines[k].strip())
PY
