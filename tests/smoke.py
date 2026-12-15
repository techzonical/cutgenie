#!/usr/bin/env python3
"""Quick test anyone can run - no footage needed.

Makes two short test clips with ffmpeg (colour bars + a tone, a moving test pattern + another tone), builds a small
project from them, starts a separate Cutgenie on port 7879 and checks the basics:
  open      the project opens with its clips
  edit      split + undo work and the clip count comes back
  text      a text layer can be added
  export    a 4 s export is written, has picture and sound, and is the right length
  close     closing the project leaves Cutgenie empty, and it opens again
  names     a duplicate and a new project are called by their own file names
  restore   saving a project whose file was trashed puts it back and says so
  cutclick  the sound has no click at a cut between two clips
  hairline  a gap shorter than half a frame between two clips plays as no gap (no blank frame)
  meter     the level meter moves when the only sound is a separate recording on A1 (camera clip has none)
  tolane    a clip moved from V3 to an empty V1 starts at 0, keeps its linked recording, and other tracks stay put
  selectall select all takes clips on every track (V1, V2+, sound clips), not only V1
  tolane2   a clip moved from V3 to the end of V1 leaves V2 and the music where they were
  linkmove  a V1 clip with a linked recording moves to V3 and back: the recording stays linked and in sync
  tracks    move V3 to V2 (clips, hide setting and height go along), insert a track above V2, delete an empty track
  shadow    a picture-in-picture shadow can point any way: at 315° it falls up-left, not down-right
  presets   a clip's look (size, shadow) saved as a preset comes back when applied, and the preset can be deleted
  shapes    star and wipe masks: the star's tip shows and the gap between its points is hidden; a wipe keeps one side
  v1move    dragging V1's name to V3: its clips go up, V2's come down to V1
  modes     magnetic carries V2 clips with V1, off overwrites like Premiere
  linktrim  trim, roll, slip and the blade on V1 keep its linked sound recording lined up
  soundfx   A1 effects work on a separate recording on A1; two presets stack (bass +6 dB and a -1 dB limiter)
  gaps      close_gaps closes it in the project; a speed change keeps every clip on whole frames with no gap
  mask      a circle mask on V1 hides the corners, keyframes grow it, export matches the preview, HLG clips too
Usage:  python3 tests/smoke.py [path/to/Cutgenie binary]      (default: .build/release/Cutgenie)
Needs: ffmpeg / ffprobe on PATH, and `swift build -c release` done first.
"""
import json, os, signal, subprocess, sys, tempfile, time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, ".build/release/Cutgenie")
CTL = os.path.join(ROOT, ".build/release/cutgeniectl")
PORT = "7879"
WORK = tempfile.mkdtemp(prefix="cutgenie-smoke-")
# the tests keep their own media library, so the person's Media panel never shows test files
env = dict(os.environ, CUTGENIE_PORT=PORT, CUTGENIE_AWAKE="1", CUTGENIE_LIBRARY=os.path.join(WORK, "library.json"))
fails = []
ran = []


def check(name, ok, detail=""):
    ran.append(name)
    print(f"{'PASS' if ok else 'FAIL'}  {name:8s} {detail}")
    if not ok:
        fails.append(name)


def ctl(*a, timeout=180):
    r = subprocess.run([CTL, *a], env=env, capture_output=True, text=True, timeout=timeout)
    try:
        return json.loads(r.stdout)
    except Exception:
        return {"ok": False, "error": (r.stdout + r.stderr).strip()}


def ff(*a):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *a], check=True)


def probe(path, entry):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", entry, "-of", "default=nw=1:nk=1", path], capture_output=True, text=True)
    return r.stdout.split()


def port_pids():
    r = subprocess.run(["lsof", "-nP", f"-iTCP:{PORT}", "-sTCP:LISTEN", "-t"], capture_output=True, text=True)
    return [int(x) for x in r.stdout.split()]


for tool in ("ffmpeg", "ffprobe"):
    if subprocess.run(["which", tool], capture_output=True).returncode != 0:
        sys.exit(f"{tool} is needed for this test (brew install ffmpeg)")
if not os.path.exists(BIN) or not os.path.exists(CTL):
    sys.exit("build first: swift build -c release")

# two 6-second test clips, 1080p 30 fps, with sound
a = os.path.join(WORK, "bars.mp4"); b = os.path.join(WORK, "pattern.mp4")
ff("-f", "lavfi", "-i", "smptehdbars=s=1920x1080:r=30:d=6", "-f", "lavfi", "-i", "sine=frequency=440:duration=6",
   "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", a)
ff("-f", "lavfi", "-i", "testsrc2=s=1920x1080:r=30:d=6", "-f", "lavfi", "-i", "sine=frequency=880:duration=6",
   "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", "-shortest", b)
# an HLG (HDR) clip, like an iPhone recording: plain white, 10-bit HEVC tagged BT.2020 / HLG
hlg = os.path.join(WORK, "hlg.mov")
ff("-f", "lavfi", "-i", "color=c=white:s=1920x1080:r=30:d=6", "-c:v", "libx265", "-tag:v", "hvc1", "-pix_fmt", "yuv420p10le",
   "-color_primaries", "bt2020", "-color_trc", "arib-std-b67", "-colorspace", "bt2020nc",
   "-x265-params", "colorprim=bt2020:transfer=arib-std-b67:colormatrix=bt2020nc:log-level=error", hlg)


def clip(i, asset, src_in, dur, off):
    return {"id": f"c{i}", "asset": asset, "sourceIn": src_in, "duration": dur, "offset": off, "audio": {"gainDb": 0},
            "color": {"exposure": 0, "contrast": 1, "saturation": 1, "temperature": 6500}}


proj = os.path.join(WORK, "smoke.cutgenie.json")
json.dump({"version": 1, "name": "smoke", "titles": [],
           "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}, {"id": "h", "path": hlg}],
           "clips": [clip(1, "a", 0, 3, 0), clip(2, "b", 1.0006, 3, 3), clip(3, "h", 0, 3, 6)],
           "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(proj, "w"))

for p in port_pids():
    os.kill(p, signal.SIGTERM)
subprocess.Popen([BIN], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
for _ in range(60):
    if port_pids():
        break
    time.sleep(0.5)
else:
    sys.exit("Cutgenie did not start")

try:
    r = ctl("open", f"path={proj}")
    st = ctl("status")
    check("open", r.get("ok") is True and st.get("clips") == 3, f"{st.get('clips')} clips, {r.get('duration', 0):.1f} s")

    ctl("split", "at=1.5"); n1 = ctl("status").get("clips"); ctl("undo"); n2 = ctl("status").get("clips")
    check("edit", n1 == 4 and n2 == 3, f"split -> {n1} clips, undo -> {n2}")

    r = ctl("add_text")
    check("text", r.get("ok") is True, r.get("error", "") or "added")

    # mask: a 600 px circle on the bars, then on the HLG clip; the corner of the frame turns black, the centre keeps the picture
    def px(path, x, y):
        r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"crop=1:1:{x}:{y},format=rgb24", "-frames:v", "1", "-f", "rawvideo", "-"],
                           capture_output=True)
        return sum(r.stdout[:3]) / 3 if len(r.stdout) >= 3 else -1

    def frame(t, name):
        f = os.path.join(WORK, name); ctl("render_frame", f"time={t}", f"out={f}"); return f
    plain = frame(1.0, "nomask.png")
    m1 = ctl("clip_mask", "clip=c1", "kind=circle", "w=600", "h=600")
    f1 = frame(1.0, "mask.png")
    sdr_ok = m1.get("ok") is True and px(plain, 60, 60) > 20 and px(f1, 60, 60) < 8 and px(f1, 960, 300) > 20
    ctl("clip_mask", "clip=c1", "at=0", "w=400", "h=400"); ctl("clip_mask", "clip=c1", "at=2", "w=1800", "h=1800", "ease=s")
    f0, f2 = frame(0.1, "k0.png"), frame(2.5, "k2.png")
    key_ok = px(f0, 960, 260) < 8 and px(f2, 960, 260) > 20     # small circle early, big one later
    fs1 = frame(1.2, "split-before.png"); ctl("split", "at=0.8"); fs2 = frame(1.2, "split-after.png"); ctl("undo")
    key_ok = key_ok and abs(px(fs1, 960, 230) - px(fs2, 960, 230)) < 6 and abs(px(fs1, 700, 540) - px(fs2, 700, 540)) < 6   # a cut keeps the animation
    mh = ctl("clip_mask", "clip=c3", "kind=rect", "w=800", "h=500", "radius=80")
    fh = frame(7.0, "hlg.png")
    hlg_ok = mh.get("ok") is True and px(fh, 60, 60) < 8 and px(fh, 960, 540) > 150 and px(fh, 562, 292) < 8   # rounded corner cut
    out_m = os.path.join(WORK, "mask.mp4")
    ctl("export", f"out={out_m}", "from=0.5", "to=1.5", "codec=h264", "mbps=8", "overwrite=true")
    still = os.path.join(WORK, "mask-export.png")
    if os.path.exists(out_m):
        ff("-ss", "0.3", "-i", out_m, "-frames:v", "1", still)
    exp_ok = os.path.exists(still) and px(still, 60, 60) < 12 and px(still, 960, 540) > 20
    pr = ctl("get_project")
    saved = json.dumps(pr)
    check("mask", sdr_ok and key_ok and hlg_ok and exp_ok and '"maskKind"' in saved,
          f"circle {sdr_ok}, keyframes {key_ok}, HLG {hlg_ok}, export {exp_ok}")

    out = os.path.join(WORK, "out.mp4")
    r = ctl("export", f"out={out}", "from=1", "to=5", "codec=hevc", "mbps=8", "overwrite=true")
    dur = float((probe(out, "format=duration") or ["0"])[0]) if os.path.exists(out) else 0
    streams = probe(out, "stream=codec_type") if os.path.exists(out) else []
    check("export", r.get("ok") is True and abs(dur - 4) < 0.15 and "video" in streams and "audio" in streams,
          f"{dur:.2f} s, streams {', '.join(streams) or 'none'}")
    # the cut between the two tones (440 Hz into 880 Hz) must not click: the biggest step between two samples stays
    # close to the tone's own (a hard splice jumps by up to the full height of the wave)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", out, "-ac", "1", "-f", "f32le", "-ar", "48000", "-"], capture_output=True).stdout if os.path.exists(out) else b""
    import array
    smp = array.array("f"); smp.frombytes(raw[: len(raw) // 4 * 4])
    jump, where = max(((abs(smp[i] - smp[i - 1]), i) for i in range(480, len(smp) - 480)), default=(1, 0))   # not the export's own first / last 10 ms
    check("cutclick", len(smp) > 48000 and jump < 0.05, f"largest step between samples {jump:.3f} at {where / 48000:.4f} s of {len(smp) / 48000:.3f} s")
    ctl("save")
    r = ctl("close_project"); st = ctl("status")
    r2 = ctl("open", f"path={proj}"); st2 = ctl("status")
    check("close", r.get("ok") is True and st.get("path") == "" and st.get("clips") == 0 and r2.get("ok") is True and st2.get("clips") == 3,
          f"after close: {st.get('clips')} clips, path '{st.get('path')}'; reopened: {st2.get('clips')} clips")
    dup = os.path.join(WORK, "Smoke v1.5 copy.cutgenie.json"); new = os.path.join(WORK, "Brand new.cutgenie.json")
    rd = ctl("duplicate_project", f"path={dup}")
    dn = json.load(open(dup)).get("name") if rd.get("ok") else None
    rn = ctl("new_project", f"path={new}"); nn = ctl("status").get("project")
    check("names", dn == "Smoke v1.5 copy" and rn.get("ok") is True and nn == "Brand new", f"copy '{dn}', new '{nn}'")
    os.rename(new, new + ".trashed"); rs = ctl("save")
    check("restore", rs.get("restored") is True and os.path.exists(new), f"save after the open project's file was removed: {rs.get('restored')}")
    # two clips 10 ms apart (less than half a frame at 30 fps): the frame at the join must not be blank
    hp = os.path.join(WORK, "hairline.cutgenie.json")
    json.dump({"version": 1, "name": "hairline", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}],
               "clips": [clip(1, "a", 0, 3, 0), clip(2, "b", 0, 3, 3.010)],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(hp, "w"))
    ctl("open", f"path={hp}")
    ho = os.path.join(WORK, "hairline.mp4")
    ctl("export", f"out={ho}", "from=2.8", "to=3.2", "codec=h264", "mbps=8", "overwrite=true")
    lum = []
    if os.path.exists(ho):
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", ho, "-vf", "scale=16:9,format=gray", "-f", "rawvideo", "-"], capture_output=True).stdout
        lum = [sum(raw[i:i + 144]) / 144 for i in range(0, len(raw) - 143, 144)]
    check("hairline", len(lum) >= 10 and min(lum) > 20, f"{len(lum)} frames, darkest {min(lum, default=0):.0f}")
    rg = ctl("close_gaps"); cs = ctl("get_project").get("project", {}).get("clips", [])
    joined = len(cs) == 2 and abs(cs[1]["offset"] - (cs[0]["offset"] + cs[0]["duration"])) < 1e-6
    ctl("set_speed", "clip=c1", "speed=1.37"); cs = sorted(ctl("get_project").get("project", {}).get("clips", []), key=lambda c: c["offset"])
    onframe = all(abs(x * 30 - round(x * 30)) < 1e-6 for c in cs for x in (c["offset"], c["offset"] + c["duration"]))
    nogap = len(cs) == 2 and abs(cs[1]["offset"] - (cs[0]["offset"] + cs[0]["duration"])) < 1e-6
    check("gaps", rg.get("closed") == 1 and joined and onframe and nogap,
          f"closed {rg.get('closed')}, joined {joined}, after speed change: on frames {onframe}, no gap {nogap}")
    mp = os.path.join(WORK, "meter.cutgenie.json")
    json.dump({"version": 1, "name": "meter", "titles": [], "assets": [{"id": "h", "path": hlg}, {"id": "b", "path": b}],
               "clips": [clip(1, "h", 0, 6, 0)],
               "audioClips": [{"id": "x1", "asset": "b", "name": "voice", "lane": 1, "offset": 0, "sourceIn": 0, "duration": 6, "gainDb": 0}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(mp, "w"))
    ctl("open", f"path={mp}"); ctl("play"); time.sleep(2); md = ctl("audio_debug"); ctl("pause")
    check("meter", md.get("hold_db", -90) > -40, f"meter peak {md.get('hold_db', -90):.0f} dB while only A1's own recording plays")
    tp = os.path.join(WORK, "tolane.cutgenie.json")
    u3 = dict(clip(3, "a", 0, 4, 1.2), lane=2, audioDetached=True); u4 = dict(clip(4, "h", 0, 4, 1.2), lane=1)
    json.dump({"version": 1, "name": "tolane", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}, {"id": "h", "path": hlg}],
               "clips": [], "upperClips": [u3, u4],
               "audioClips": [{"id": "au1", "asset": "b", "name": "voice", "lane": 1, "offset": 1.2, "sourceIn": 0.5, "duration": 4, "gainDb": -2, "link": "c3"}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(tp, "w"))
    ctl("open", f"path={tp}"); ctl("to_lane", "clip=c3", "lane=0", "at=1.2"); pj = ctl("get_project").get("project", {})
    v1 = pj.get("clips", []); up = pj.get("upperClips", [])
    ok = (len(v1) == 1 and v1[0]["offset"] == 0 and (v1[0].get("audioSource") or {}).get("asset") == "b"
          and abs(v1[0]["audioSource"]["sourceIn"] - 0.5) < 1e-6 and len(up) == 1 and abs(up[0]["offset"] - 1.2) < 1e-6)
    check("tolane", ok, f"V1 starts at {v1[0]['offset'] if v1 else '-'}, sound {(v1[0].get('audioSource') or {}).get('asset') if v1 else '-'}, V2 at {up[0]['offset'] if up else '-'}")
    # V3 -> V1 when V1 already has a clip: it joins the end of the storyline; the V2 clip and the sound don't move
    json.dump({"version": 1, "name": "tolane2", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}, {"id": "h", "path": hlg}],
               "clips": [clip(1, "b", 0, 3, 0)], "upperClips": [dict(clip(3, "a", 0, 2, 8), lane=2), dict(clip(4, "h", 0, 2, 5), lane=1)],
               "audioClips": [{"id": "m1", "asset": "b", "name": "music", "lane": 2, "offset": 4, "sourceIn": 0, "duration": 2, "gainDb": 0}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(tp, "w"))
    ctl("open", f"path={tp}"); ctl("to_lane", "clip=c3", "lane=0", "at=8"); pj = ctl("get_project").get("project", {})
    v1 = sorted(pj.get("clips", []), key=lambda c: c["offset"]); up = pj.get("upperClips", []); ac = pj.get("audioClips", [])
    ok = [c["offset"] for c in v1] == [0, 3] and up and abs(up[0]["offset"] - 5) < 1e-6 and ac and abs(ac[0]["offset"] - 4) < 1e-6
    check("tolane2", bool(ok), f"V1 at {[c['offset'] for c in v1]}, V2 at {up[0]['offset'] if up else '-'}, music at {ac[0]['offset'] if ac else '-'}")
    lp = os.path.join(WORK, "linkmove.cutgenie.json")
    json.dump({"version": 1, "name": "linkmove", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}],
               "clips": [dict(clip(1, "a", 0, 4, 0), audioDetached=True)],
               "audioClips": [{"id": "w1", "asset": "b", "name": "voice", "lane": 1, "offset": 0, "sourceIn": 0.5, "duration": 4, "gainDb": 0, "link": "c1"}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(lp, "w"))
    ctl("open", f"path={lp}"); r1 = ctl("to_lane", "clip=c1", "lane=2", "at=2"); pj = ctl("get_project").get("project", {})
    up = pj.get("upperClips", []); ac = pj.get("audioClips", [])
    up_ok = r1.get("ok") is True and up and up[0]["offset"] == 2 and ac and ac[0].get("link") == "c1" and ac[0]["offset"] == 2
    ctl("to_lane", "clip=c1", "lane=0", "at=2"); pj = ctl("get_project").get("project", {}); v1 = pj.get("clips", [])
    back_ok = v1 and v1[0]["offset"] == 0 and (v1[0].get("audioSource") or {}).get("asset") == "b" and abs(v1[0]["audioSource"]["sourceIn"] - 0.5) < 1e-6
    check("linkmove", bool(up_ok and back_ok), f"to V3: clip and sound at {up[0]['offset'] if up else '-'} / {ac[0]['offset'] if ac else '-'}, linked {bool(ac and ac[0].get('link'))}; back on V1 with its sound {bool(back_ok)}")
    lt = os.path.join(WORK, "linktrim.cutgenie.json")
    json.dump({"version": 1, "name": "linktrim", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}],
               "clips": [dict(clip(1, "a", 0, 4, 0), audioDetached=True), dict(clip(2, "a", 1, 4, 4), audioDetached=True)],
               "upperClips": [dict(clip(5, "a", 0, 1, 5), lane=1)],
               "audioClips": [{"id": "w1", "asset": "b", "name": "v1", "lane": 1, "offset": 0, "sourceIn": 0.5, "duration": 4, "gainDb": 0, "link": "c1"},
                              {"id": "w2", "asset": "b", "name": "v2", "lane": 1, "offset": 4, "sourceIn": 1.5, "duration": 4, "gainDb": 0, "link": "c2"}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(lt, "w"))
    ctl("open", f"path={lt}"); ctl("drag_edit", "clip=c1", "mode=trim_end", "delta=-1", "magnetic=true")
    ctl("drag_edit", "clip=c1", "mode=trim_start", "delta=0.5", "magnetic=true")
    pj = ctl("get_project").get("project", {}); cs = {c["id"]: c for c in pj["clips"]}; ws = {w["id"]: w for w in pj["audioClips"]}
    def same(c, w): return abs(c["offset"] - w["offset"]) < 1e-3 and abs(c["duration"] - w["duration"]) < 1e-3
    ok = same(cs["c1"], ws["w1"]) and same(cs["c2"], ws["w2"]) and abs(ws["w1"]["sourceIn"] - 1.0) < 1e-3
    up_at = pj["upperClips"][0]["offset"]; ok = ok and abs(up_at - 3.5) < 1e-3     # V2 clip above rippled with both trims
    w2in = ws["w2"]["sourceIn"]
    ctl("roll", f"at={cs['c1']['offset'] + cs['c1']['duration']}", "delta=0.5")
    ctl("slip", "clip=c2", "delta=0.2")
    pj = ctl("get_project").get("project", {}); cs = {c["id"]: c for c in pj["clips"]}; ws = {w["id"]: w for w in pj["audioClips"]}
    ok = ok and same(cs["c1"], ws["w1"]) and same(cs["c2"], ws["w2"]) and abs(ws["w2"]["sourceIn"] - (w2in + 0.7)) < 1e-3
    # blade a clip whose sound starts before it (edges not lined up): both halves of the sound stay cut
    json.dump({"version": 1, "name": "linkcut", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "b", "path": b}],
               "clips": [dict(clip(1, "a", 1, 4, 1), audioDetached=True)],
               "audioClips": [{"id": "w1", "asset": "b", "name": "v1", "lane": 1, "offset": 0.5, "sourceIn": 0, "duration": 5, "gainDb": 0, "link": "c1"}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(lt, "w"))
    ctl("open", f"path={lt}"); ctl("blade_selected", "at=3", "ids=c1")
    # magnetic: a gap made on V1 closes (the clip that started at 1 moved to 0, its sound with it)
    pj = ctl("get_project").get("project", {}); gap_ok = min(c["offset"] for c in pj["clips"]) < 1e-3
    au = sorted(ctl("get_project").get("project", {}).get("audioClips", []), key=lambda w: w["offset"])
    cut_ok = gap_ok and len(au) == 2 and abs(au[0]["offset"] + au[0]["duration"] - 2) < 1e-3 and abs(au[1]["offset"] - 2) < 1e-3
    ok = ok and cut_ok
    check("linktrim", ok, f"V1 c1 {cs['c1']['offset']:.2f}+{cs['c1']['duration']:.2f} sound {ws['w1']['offset']:.2f}+{ws['w1']['duration']:.2f} (in {ws['w1']['sourceIn']:.2f}); c2 {cs['c2']['offset']:.2f} sound {ws['w2']['offset']:.2f}")
    # magnetic on (Final Cut): a V1 clip moved carries the V2 clip on it; off (Premiere): dropping over a clip overwrites it
    mp = os.path.join(WORK, "modes.cutgenie.json")
    json.dump({"version": 1, "name": "modes", "titles": [], "assets": [{"id": "a", "path": a}],
               "clips": [clip(1, "a", 0, 4, 0), clip(2, "a", 1, 4, 4)], "upperClips": [dict(clip(5, "a", 0, 1, 5), lane=1)],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(mp, "w"))
    ctl("open", f"path={mp}"); ctl("drag_edit", "clip=c2", "mode=move", "delta=-4", "magnetic=true")
    pj = ctl("get_project").get("project", {}); v2 = pj["upperClips"][0]["offset"]
    ctl("undo"); ctl("drag_edit", "clip=c2", "mode=move", "delta=-2", "magnetic=false")
    pj = ctl("get_project").get("project", {}); v1 = sorted((c["offset"], c["duration"]) for c in pj["clips"])
    check("modes", abs(v2 - 1) < 1e-3 and v1 == [(0, 2), (2, 4)], f"V2 clip went with its V1 clip to {v2:.2f}; overwrite left {v1}")
    kp = os.path.join(WORK, "tracks.cutgenie.json")
    json.dump({"version": 1, "name": "tracks", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "h", "path": hlg}],
               "clips": [clip(1, "a", 0, 3, 0)], "upperClips": [dict(clip(2, "h", 0, 2, 0), lane=1), dict(clip(3, "a", 0, 2, 0), lane=2)],
               "hiddenTracks": ["V3"], "trackHeights": {"V3": 90},
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(kp, "w"))
    ctl("open", f"path={kp}"); m = ctl("move_track", "track=V3", "to=V2"); pj = ctl("get_project").get("project", {})
    lanes = {u["id"]: u.get("lane") for u in pj.get("upperClips", [])}
    mv = m.get("ok") is True and lanes == {"c2": 2, "c3": 1} and pj.get("hiddenTracks") == ["V2"] and pj.get("trackHeights", {}).get("V2") == 90
    ad = ctl("add_track", "kind=graphics", "above=V2"); pj = ctl("get_project").get("project", {})
    lanes2 = {u["id"]: u.get("lane") for u in pj.get("upperClips", [])}
    ins = ad.get("track") == "V3" and lanes2 == {"c2": 3, "c3": 1}
    de = ctl("delete_track", "track=V3"); pj = ctl("get_project").get("project", {})
    lanes3 = {u["id"]: u.get("lane") for u in pj.get("upperClips", [])}
    full = ctl("delete_track", "track=V2")
    dl = de.get("ok") is True and lanes3 == {"c2": 2, "c3": 1} and full.get("ok") is False
    check("tracks", mv and ins and dl, f"move {mv} {lanes}, insert {ins} {lanes2}, delete {dl} {lanes3}")
    ctl("open", f"path={kp}"); v = ctl("move_track", "track=V1", "to=V3"); pj = ctl("get_project").get("project", {})
    main = [c["id"] for c in pj.get("clips", [])]; up = {u["id"]: u.get("lane") for u in pj.get("upperClips", [])}
    check("v1move", v.get("ok") is True and main == ["c2"] and up == {"c3": 1, "c1": 2}, f"V1 to V3: V1 now {main}, above {up}")
    sp = os.path.join(WORK, "shadow.cutgenie.json")
    json.dump({"version": 1, "name": "shadow", "titles": [], "assets": [{"id": "a", "path": a}, {"id": "w", "path": hlg}],
               "clips": [clip(1, "w", 0, 3, 0)], "upperClips": [dict(clip(2, "a", 0, 3, 0), lane=1)],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(sp, "w"))
    ctl("open", f"path={sp}"); ctl("pip", "clip=c2", "scale=0.5", "shadow=1,0,40,315")
    fs = frame(1.0, "shadow.png")
    ul, dr = px(fs, 455, 250), px(fs, 1465, 830)       # just outside the half-size picture: up-left corner, down-right corner
    check("shadow", ul < 40 and dr > 150, f"up-left {ul:.0f} (shadow), down-right {dr:.0f} (clear)")
    sv = ctl("save_clip_preset", "clip=c2", "name=smoke look")
    ctl("pip", "clip=c2", "scale=1", "shadow=0,0,0,135"); cleared = px(frame(1.0, "cleared.png"), 455, 250)
    ap = ctl("apply_clip_preset", "name=smoke look", "ids=c2"); back = px(frame(1.0, "preset.png"), 455, 250)
    dl = ctl("delete_clip_preset", "name=smoke look")
    check("presets", sv.get("ok") is True and ap.get("ok") is True and cleared > 60 and back < 40 and "smoke look" not in dl.get("presets", ["x"]),
          f"cleared corner {cleared:.0f}, after preset {back:.0f}, deleted {'smoke look' not in dl.get('presets', ['x'])}")
    # star (700 px) over white: top tip shows the bars, the notch between two upper points is clear (white V1)
    ctl("pip", "clip=c2", "scale=1", "shadow=0,0,0,135")
    st = ctl("clip_mask", "clip=c2", "kind=star", "w=700", "h=700")
    fstar = frame(1.0, "star.png")
    tip, notch = px(fstar, 960, 540 - 300), px(fstar, 960 + 150, 540 - 250)
    wp = ctl("clip_mask", "clip=c2", "kind=wipe", "w=0", "h=0", "rotation=90", "feather=0")
    fw = frame(1.0, "wipe.png")
    left, right = px(fw, 300, 540), px(fw, 1600, 540)
    check("shapes", st.get("ok") is True and wp.get("ok") is True and tip < 240 and notch > 250 and (left > 250) != (right > 250),
          f"star tip {tip:.0f}, notch {notch:.0f}; wipe left {left:.0f}, right {right:.0f}")
    noise = os.path.join(WORK, "noise.wav")
    ff("-f", "lavfi", "-i", "anoisesrc=color=pink:amplitude=0.25:d=6", "-ar", "48000", noise)
    np_ = os.path.join(WORK, "noise.cutgenie.json")
    json.dump({"version": 1, "name": "noise", "titles": [], "assets": [{"id": "h", "path": hlg}, {"id": "n", "path": noise}],
               "clips": [clip(1, "h", 0, 6, 0)],
               "audioClips": [{"id": "x1", "asset": "n", "name": "noise", "lane": 1, "offset": 0, "sourceIn": 0, "duration": 6, "gainDb": 0}],
               "settings": {"width": 1920, "height": 1080, "fps": 30, "colorSpace": "rec709"}}, open(np_, "w"))
    def stats(path, lp):
        af = ("lowpass=f=120,lowpass=f=120," if lp else "") + "astats"
        r = subprocess.run(["ffmpeg", "-v", "info", "-i", path, "-vn", "-af", af, "-f", "null", "-"], capture_output=True, text=True).stderr
        rms = [float(l.split()[-1]) for l in r.splitlines() if "RMS level dB" in l]; pk = [float(l.split()[-1]) for l in r.splitlines() if "Peak level dB" in l]
        return (rms[-1] if rms else -99), (pk[-1] if pk else 99)
    ctl("open", f"path={np_}"); ctl("audio_track", "track=A1")
    o1 = os.path.join(WORK, "dry.mp4"); ctl("export", f"out={o1}", "from=1", "to=5", "codec=h264", "mbps=4", "overwrite=true")
    ctl("apply_audio_preset", "name=Bass boost", "mode=add"); ctl("apply_audio_preset", "name=Loudness safe (limiter -1 dB)", "mode=add")
    o2 = os.path.join(WORK, "wet.mp4"); ctl("export", f"out={o2}", "from=1", "to=5", "codec=h264", "mbps=4", "overwrite=true")
    b1, _ = stats(o1, True); b2, _ = stats(o2, True); _, pk2 = stats(o2, False)
    check("soundfx", 4.5 < b2 - b1 < 7.5 and pk2 <= -0.5, f"bass {b1:.1f} -> {b2:.1f} dB ({b2 - b1:+.1f}), peak after {pk2:.1f} dB")
    ctl("open", f"path={tp}"); sa = ctl("select_items", "all=true")
    check("selectall", sa.get("selected") == 4, f"{sa.get('selected')} of 4 items (V1, V2 and V3 clips, music)")
    # a 30 fps file used twice in a 23.976 project: the second copy keeps its own length (it once became start + length)
    fr = os.path.join(WORK, "rate.cutgenie.json")
    nr = ctl("new_project", f"path={fr}", "fps=23.976"); ctl("add_clip", f"path={a}"); ctl("add_clip", f"path={b}"); ctl("add_clip", f"path={a}")
    pj = ctl("get_project").get("project", {}); ds = [round(c["duration"], 2) for c in pj.get("clips", [])]
    check("framerate", nr.get("ok") is True and len(ds) == 3 and all(5.9 < d < 6.1 for d in ds) and abs(pj["settings"]["fps"] - 23.976) < 1e-3,
          f"lengths {ds}, project fps {pj.get('settings', {}).get('fps')}")
    # Claude and the person at the same time: a project named with project= is edited in the background, the window keeps its own
    pa, pb = os.path.join(WORK, "window.cutgenie.json"), os.path.join(WORK, "claude.cutgenie.json")
    ctl("new_project", f"path={pa}"); ctl("add_clip", f"path={a}")
    nb = ctl("new_project", f"path={pb}", f"project={pb}"); ctl("add_clip", f"path={b}", f"project={pb}"); ctl("add_clip", f"path={a}", f"project={pb}")
    win = ctl("status").get("path", ""); on_disk = len(json.load(open(pb)).get("clips", []))
    ctl("open", f"path={pb}"); here = ctl("status", f"project={pb}"); ctl("add_clip", f"path={b}", f"project={pb}")
    shown = len(ctl("get_project").get("project", {}).get("clips", []))
    check("parallel", nb.get("ok") is True and os.path.samefile(win, pa) and on_disk == 2 and here.get("clips") == 2 and shown == 3,
          f"window kept {os.path.basename(win)}; Claude's project saved with {on_disk} clips; after the window opened it, {shown} clips there")
    # each project has its own media list: files brought in while it is open belong to it, a new project starts empty
    m1, m2 = os.path.join(WORK, "media1.cutgenie.json"), os.path.join(WORK, "media2.cutgenie.json")
    ctl("new_project", f"path={m1}"); ctl("lib_add", f"path={hlg}", "no_watch=true"); ctl("save")
    one = ctl("get_project").get("project", {}).get("media") or []
    ctl("new_project", f"path={m2}"); two = ctl("get_project").get("project", {}).get("media") or []
    check("projectmedia", one == [os.path.realpath(hlg)] or one == [hlg], f"first project lists {one}, new project lists {two}") if not two else check("projectmedia", False, f"new project already lists {two}")
    # virtual stabilisation: a shaky clip is measured, steadied and zoomed in a little; the picture between frames stops jumping
    still = os.path.join(WORK, "still.png"); shaky = os.path.join(WORK, "shaky.mp4")
    ff("-f", "lavfi", "-i", "testsrc2=s=2400x1350:d=1", "-frames:v", "1", still)
    ff("-loop", "1", "-r", "30", "-i", still, "-f", "lavfi", "-i", "sine=frequency=440:duration=3", "-t", "3", "-vf",
       "crop=1920:1080:x='240+60*sin(n*1.3)':y='135+40*sin(n*1.9)',format=yuv420p", "-c:v", "libx264", "-c:a", "aac", "-shortest", shaky)
    sp2 = os.path.join(WORK, "steady.cutgenie.json")
    ctl("new_project", f"path={sp2}", "fps=30"); ctl("add_clip", f"path={shaky}"); st = ctl("stabilize", "clip=c1", "amount=0.6")
    def moved(t1, t2):
        f1, f2 = frame(t1, "s1.png"), frame(t2, "s2.png")
        return sum(abs(px(f1, x, y) - px(f2, x, y)) for x in range(300, 1700, 140) for y in range(200, 900, 140))
    calm = moved(1.0, 1.0 + 1 / 30)
    ctl("stabilize", "clip=c1", "amount=0"); shake = moved(1.0, 1.0 + 1 / 30)
    check("stabilize", st.get("ok") is True and st.get("zoom", 1) > 1.01 and calm < shake * 0.3,
          f"zoom {st.get('zoom')}; picture change between two frames {calm:.0f} steadied vs {shake:.0f} as shot")
    # a phone clip stored lying down (shown turned upright) steadies along the right directions
    rot = os.path.join(WORK, "portrait.mp4"); land = os.path.join(WORK, "land.mp4")
    ff("-loop", "1", "-r", "30", "-i", still, "-t", "2", "-vf",
       "crop=1920:1080:x='240+30*sin(n*1.3)':y='135+20*sin(n*1.9)',format=yuv420p", "-c:v", "libx264", land)
    ff("-display_rotation:v:0", "90", "-i", land, "-c", "copy", rot)
    ctl("new_project", f"path={os.path.join(WORK, 'portrait.cutgenie.json')}", "width=1080", "height=1920", "fps=30")
    ctl("add_clip", f"path={rot}"); pst = ctl("stabilize", "clip=c1", "amount=0.6")
    def moved_p(t1, t2):
        f1, f2 = frame(t1, "r1.png"), frame(t2, "r2.png")
        return sum(abs(px(f1, x, y) - px(f2, x, y)) for x in range(200, 900, 100) for y in range(300, 1600, 150))
    pcalm = moved_p(1.0, 1.0 + 1 / 30)
    ctl("stabilize", "clip=c1", "amount=0"); pshake = moved_p(1.0, 1.0 + 1 / 30)
    check("stabturned", pst.get("ok") is True and pcalm < pshake * 0.3, f"phone clip lying down: change {pcalm:.0f} steadied vs {pshake:.0f} as shot")
    # a clip with no sound track at all (silent B-roll, a screen recording) exports
    ctl("new_project", f"path={os.path.join(WORK, 'silent.cutgenie.json')}", "fps=30"); ctl("add_clip", f"path={land}")
    sout = os.path.join(WORK, "silent.mp4"); se = ctl("export", f"out={sout}", "codec=h264", "overwrite=true")
    check("silentexport", se.get("ok") is True and os.path.exists(sout), f"{se}")
finally:
    for p in port_pids():
        os.kill(p, signal.SIGTERM)

print(f"\n{len(ran) - len(fails)} of {len(ran)} smoke checks passed  (files in {WORK})")
sys.exit(1 if fails else 0)
