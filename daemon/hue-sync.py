#!/usr/bin/env python3
"""Hue desktop sync daemon: screen / music / cursor -> entertainment lights.
REST API (no clientkey on bridge user, so no DTLS HueStream). Snapshot/restore.
Control via ~/.config/hue-sync/config.json (hue-syncctl edits it)."""
import colorsys, json, math, os, re, signal, subprocess, sys, threading, time
import urllib.request
from pathlib import Path

os.environ.setdefault("XDG_RUNTIME_DIR", "/run/user/1000")
os.environ.setdefault("DBUS_SESSION_BUS_ADDRESS", "unix:path=/run/user/1000/bus")
os.environ.setdefault("DISPLAY", ":0")
os.environ.setdefault("WAYLAND_DISPLAY", "wayland-1")
CFG = Path.home() / ".config/hue-sync/config.json"
STATE = Path.home() / ".config/hue-sync/state.json"
DEFAULTS = {"mode": "off", "media_gate": False, "group_id": "200", "interval": 0.35}

def load_cfg():
    c = dict(DEFAULTS)
    try: c.update(json.loads(CFG.read_text()))
    except Exception: pass
    return c

def save_cfg(c):
    CFG.parent.mkdir(parents=True, exist_ok=True)
    CFG.write_text(json.dumps(c, indent=1))

def bridge():
    t = (Path.home() / ".config/plasma-org.kde.plasma.desktop-appletsrc").read_text(errors="ignore")
    return re.search(r"bridgeIp=(\S+)", t).group(1), re.search(r"username=(\S+)", t).group(1)

IP, USER = bridge()
def api(path, method="GET", body=None):
    req = urllib.request.Request(f"http://{IP}/api/{USER}/{path}", method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=4) as r:
        return json.load(r)

def rgb_to_xy(r, g, b):
    def f(c):
        c /= 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = f(r), f(g), f(b)
    X = r * 0.664511 + g * 0.154324 + b * 0.162028
    Y = r * 0.283881 + g * 0.668433 + b * 0.047685
    Z = r * 0.000088 + g * 0.072310 + b * 0.986039
    s = X + Y + Z
    return [X / s, Y / s] if s else [0.3127, 0.3290]

class Sync:
    def __init__(self):
        self.snapshot = None; self.active = False; self.cursor = (0, 0)
        self.music_proc = None; self.stop = False
        self.cursor_ts = 0.0; self.last_kwin_check = 0.0; self.last_pushed = {}
        self.music_sink = None; self.music_sink_check = 0.0
        self.band_peak = [1e-6] * 5; self.band_smooth = [0.0] * 5
        self.bass_avg = 0.0; self.beat = 0.0; self.debug = {}
        self._ent_entries = []; self._ent_gid = None; self._ent_ts = 0.0
        self.screen_w, self.screen_h = self._geometry()
    def _geometry(self):
        # Primary enabled output geometry (DP-3 3440x1440 @0,0 on Zak's box);
        # fall back to that size. Cursor coords are in global logical space.
        try:
            env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/1000",
                       DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus",
                       DISPLAY=":0", WAYLAND_DISPLAY="wayland-1")
            out = subprocess.check_output(["kscreen-doctor", "-o"], env=env,
                                          text=True, timeout=5, stderr=subprocess.DEVNULL)
            out = re.sub(r"\x1b\[[0-9;]*m", "", out)
            best = None
            for block in re.split(r"(?m)^Output: ", out)[1:]:
                if "\n\tdisabled" in block or "\n\tenabled" not in block:
                    continue
                m = re.search(r"Geometry:\s*(-?\d+),(-?\d+)\s+(\d+)x(\d+)", block)
                if m:
                    x, y, w, h = map(int, m.groups())
                    if best is None or (x == 0 and y == 0):
                        best = (w, h)
            if best: return best
        except Exception:
            pass
        return 3440, 1440
    def lights(self, gid):
        return api(f"groups/{gid}")["lights"]
    def take_snapshot(self, gid):
        self.last_pushed = {}
        self.snapshot = {}
        all_l = api("lights")
        for lid in self.lights(gid):
            s = all_l[lid]["state"]
            self.snapshot[lid] = {k: s[k] for k in ("on", "bri", "xy", "ct", "hue", "sat", "colormode") if k in s}
    def restore(self):
        if not self.snapshot: return
        for lid, s in self.snapshot.items():
            body = {"on": True, "transitiontime": 4, "bri": s.get("bri", 254)}
            if s.get("colormode") == "ct" and "ct" in s: body["ct"] = s["ct"]
            elif "xy" in s: body["xy"] = s["xy"]
            try:
                api(f"lights/{lid}/state", "PUT", body)
                if not s["on"]: api(f"lights/{lid}/state", "PUT", {"on": False, "transitiontime": 4})
            except Exception: pass
        self.snapshot = None; self.last_pushed = {}
    def push(self, gid, colors, transition=1):
        """colors: list of (r,g,b,bri) mapped across lights. Skips unchanged
        lights so REST rate stays well under bridge limits."""
        lids = self.lights(gid)
        sent = 0
        for i, lid in enumerate(lids):
            r, g, b, bri = colors[min(i * len(colors) // max(len(lids), 1), len(colors) - 1)]
            bri = max(1, min(254, int(bri))); xy = rgb_to_xy(r, g, b)
            last = self.last_pushed.get(lid)
            if last and abs(last[0] - xy[0]) < 0.004 and abs(last[1] - xy[1]) < 0.004 \
                    and abs(last[2] - bri) < 4:
                continue
            try:
                resp = api(f"lights/{lid}/state", "PUT",
                           {"on": True, "bri": bri, "xy": xy, "transitiontime": transition})
                if isinstance(resp, list) and resp and "error" in resp[0]:
                    print("hue push error", lid, resp[0]["error"], flush=True)
                else:
                    self.last_pushed[lid] = (xy[0], xy[1], bri); sent += 1
            except Exception as e:
                print("hue push failed", lid, e, flush=True)
        return sent
    # --- sources ---
    def screen_colors(self):
        env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/1000", DISPLAY=":0",
                   WAYLAND_DISPLAY="wayland-1", DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus")
        subprocess.run(["spectacle", "-b", "-n", "-o", "/tmp/hue-sync.png"], env=env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
        from PIL import Image
        im = Image.open("/tmp/hue-sync.png").convert("RGB")
        w, h = im.size
        im = im.crop((0, 0, w, h // 2)) if h > w else im  # top display of stacked pair
        small = im.resize((96, 54))
        px = list(small.getdata()); W = 96
        zones = []
        for z in range(5):
            sel = [px[y * W + x] for y in range(54) for x in range(z * W // 5, (z + 1) * W // 5)]
            # saturation-weighted average so colours pop
            tr = tg = tb = tw = 0.0
            for r, g, b in sel[::7]:
                mx, mn = max(r, g, b), min(r, g, b)
                wt = 1 + 3 * (mx - mn) / 255.0
                tr += r * wt; tg += g * wt; tb += b * wt; tw += wt
            r, g, b = tr / tw, tg / tw, tb / tw
            hh, ss, vv = colorsys.rgb_to_hsv(r/255, g/255, b/255)
            r, g, b = [c*255 for c in colorsys.hsv_to_rgb(hh, min(1, ss*2.2), max(vv, 0.55))]
            bri = 70 + 184 * max(vv, 0.35)
            zones.append((r, g, b, bri))
        return zones
    def _music_sink(self):
        """Sink actually carrying app audio. Default is 'combined' (feeds the
        USB DAC), but apps playing straight to the DAC bypass its monitor,
        so follow sink-inputs, ignoring the combine module's own stream."""
        now = time.time()
        if self.music_sink and now - self.music_sink_check < 2.0:
            return self.music_sink
        self.music_sink_check = now
        env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/1000")
        try:
            sinks = {}
            out = subprocess.check_output(["pactl", "list", "short", "sinks"],
                                          env=env, text=True, timeout=3)
            for line in out.splitlines():
                p = line.split("\t")
                if len(p) >= 2: sinks[p[0]] = p[1]
            chosen = None
            out = subprocess.check_output(["pactl", "list", "sink-inputs"],
                                          env=env, text=True, timeout=3)
            for block in re.split(r"(?m)^Sink Input #", out)[1:]:
                if 'media.name = "combined output"' in block:
                    continue
                m = re.search(r"(?m)^\s*Sink:\s*(\d+)", block)
                if m and m.group(1) in sinks:
                    chosen = sinks[m.group(1)]; break
            if not chosen:
                chosen = subprocess.check_output(["pactl", "get-default-sink"],
                                                 env=env, text=True, timeout=3).strip()
            self.music_sink = chosen
        except Exception as e:
            print("music sink detect failed", e, flush=True)
            if not self.music_sink: self.music_sink = "combined"
        return self.music_sink
    def music_colors(self):
        import numpy as np
        sink = self._music_sink()
        if not self.music_proc or self.music_proc.poll() is not None \
                or getattr(self, "_parec_sink", None) != sink:
            if self.music_proc and self.music_proc.poll() is None:
                self.music_proc.terminate()
            self._parec_sink = sink
            env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/1000")
            self.music_proc = subprocess.Popen(
                ["parec", f"--device={sink}.monitor", "--format=s16le",
                 "--rate=22050", "--channels=1", "--latency-msec=50"],
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env)
            print("music: listening to", sink + ".monitor", flush=True)
        # Read exactly one 2048-sample frame (~93 ms); stdout.read(n) on a
        # pipe may return short reads that smear the FFT.
        data = b""
        fd = self.music_proc.stdout.fileno()
        while len(data) < 4096:
            chunk = os.read(fd, 4096 - len(data))
            if not chunk: break
            data += chunk
        if len(data) < 1024:
            self.debug = {"music_sink": sink, "rms": 0.0, "bands": [0]*5, "beat": 0.0}
            return [(20, 20, 60, 25)] * 5
        a = np.frombuffer(data[:len(data) // 2 * 2], dtype=np.int16).astype(float) / 32768.0
        rms = float(np.sqrt(np.mean(a * a)))
        spec = np.abs(np.fft.rfft(a * np.hanning(len(a)))) / (len(a) / 2)
        freqs = np.fft.rfftfreq(len(a), 1 / 22050.0)
        edges = [(30, 120), (120, 400), (400, 1200), (1200, 4000), (4000, 10000)]
        # Fixed hue per band: bass red, low-mid orange/yellow, mid green/cyan,
        # high blue, treble magenta. Colour NEVER cycles with time; only
        # brightness/value react to level, so silence = dim and still.
        hues = [0.0, 0.09, 0.38, 0.62, 0.85]
        levels = []
        for i, (lo, hi) in enumerate(edges):
            band = spec[(freqs >= lo) & (freqs < hi)]
            e = float(np.sqrt(np.mean(band ** 2))) if len(band) else 0.0
            # Per-band AGC: peak decays slowly, level is relative to recent peak.
            self.band_peak[i] = max(e, self.band_peak[i] * 0.995, 1e-5)
            lvl = min(1.0, e / self.band_peak[i]) if rms > 0.0015 else 0.0
            # Fast attack, slower release so beats punch and decay visibly.
            prev = self.band_smooth[i]
            self.band_smooth[i] = lvl if lvl > prev else prev * 0.72 + lvl * 0.28
            levels.append(self.band_smooth[i])
        # Beat: bass level jumping above its rolling average.
        bass = levels[0]
        self.bass_avg = self.bass_avg * 0.92 + bass * 0.08
        if rms > 0.01 and bass > max(0.55, self.bass_avg * 1.35):
            self.beat = 1.0
        else:
            self.beat *= 0.55
        self.debug = {"music_sink": sink, "rms": round(rms, 4),
                      "bands": [round(x, 2) for x in levels],
                      "beat": round(self.beat, 2)}
        out = []
        for i in range(5):
            lvl = levels[i]
            pulse = self.beat if i < 2 else self.beat * 0.4
            v = 0.06 + 0.94 * min(1.0, lvl * 0.85 + pulse * 0.45)
            bri = 12 + 242 * min(1.0, lvl * 0.8 + pulse * 0.5 + min(1.0, rms * 3) * 0.15)
            if rms <= 0.0015:  # silence: dim deep blue, no motion at all
                out.append((15, 15, 70, 22))
            else:
                r, g, b = colorsys.hsv_to_rgb(hues[i], 0.95, v)
                out.append((r * 255, g * 255, b * 255, bri))
        return out
    def _entertainment_entries(self, gid):
        """Ordered (light_id, [x, y, z]) for the entertainment group,
        cached 30 s. Locations: x -1 left..1 right, z -1 floor..1 ceiling."""
        now = time.time()
        if self._ent_entries and self._ent_gid == gid and now - self._ent_ts < 30:
            return self._ent_entries
        g = api(f"groups/{gid}")
        locs = g.get("locations") or {}
        entries = []
        for i, lid in enumerate(g.get("lights") or []):
            loc = locs.get(lid)
            if not loc or len(loc) < 3:
                n = max(1, len(g.get("lights") or []))
                loc = [-1 + 2 * i / max(1, n - 1) if n > 1 else 0, 0, 0]
            entries.append((lid, loc))
        self._ent_entries = entries; self._ent_gid = gid; self._ent_ts = now
        return entries
    def cursor_colors(self):
        x, y = self.cursor
        # White only, no colour: every lamp neutral white, brightness by
        # proximity of the cursor (mapped onto the TV plane: screen x ->
        # room x, screen y -> height z) to each lamp's entertainment
        # position. Nearest lamp always full, far lamps dim to a floor of 15.
        xn = min(1.0, max(0.0, x / max(1, self.screen_w)))
        yn = min(1.0, max(0.0, y / max(1, self.screen_h)))
        cx, cz = 2 * xn - 1, 1 - 2 * yn
        gid = str(load_cfg().get("group_id", "200"))
        weights = []
        for lid, loc in self._entertainment_entries(gid):
            lx = min(1.0, max(-1.0, float(loc[0])))
            lz = min(1.0, max(-1.0, float(loc[2])))
            d2 = (cx - lx) ** 2 + (cz - lz) ** 2
            weights.append(math.exp(-d2 / (2 * 0.65 ** 2)))
        # Normalise so the nearest lamp is always full: a white spotlight
        # that follows the cursor, even into corners with no lamp nearby.
        wmax = max(weights) if weights else 1.0
        bris = [round(15 + 239 * w / wmax) for w in weights]
        out = [(255, 255, 255, bri) for bri in bris]
        if not out:
            out = [(255, 255, 255, 254)] * 5; bris = [254] * 5
        self.debug = {"cursor_xy": [x, y],
                      "cursor_norm": [round(xn, 3), round(yn, 3)],
                      "cursor_white_bri": bris,
                      "cursor_age_s": round(time.time() - self.cursor_ts, 2) if self.cursor_ts else None}
        return out
    def media_playing(self):
        try:
            out = subprocess.check_output(["busctl", "--user", "list"], text=True, timeout=3)
            for line in out.splitlines():
                name = line.split()[0]
                if name.startswith("org.mpris.MediaPlayer2."):
                    st = subprocess.check_output(["busctl", "--user", "get-property", name,
                        "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "PlaybackStatus"],
                        text=True, timeout=3)
                    if "Playing" in st: return True
        except Exception: pass
        try:
            out = subprocess.check_output(["pactl", "list", "short", "sink-inputs"], text=True, timeout=3)
            return bool(out.strip())
        except Exception:
            return False
    def run(self):
        signal.signal(signal.SIGTERM, lambda *a: setattr(self, "stop", True))
        signal.signal(signal.SIGINT, lambda *a: setattr(self, "stop", True))
        threading.Thread(target=self._dbus, daemon=True).start()
        self._kwin_cursor()
        while not self.stop:
            cfg = load_cfg(); mode = cfg["mode"]; gid = str(cfg["group_id"])
            want = mode in ("screen", "music", "cursor")
            if want and cfg.get("media_gate") and not self.media_playing():
                want = False
            if want and not self.active:
                self.take_snapshot(gid); self.active = True
            if not want and self.active:
                self.restore(); self.active = False
            if mode != "music" and self.music_proc and self.music_proc.poll() is None:
                self.music_proc.terminate(); self.music_proc = None
            # Cursor keepalive: the KWin script dies silently (e.g. plasmashell
            # reload) leaving a frozen position. If no update for >3s in
            # cursor mode, reload it. This was the "cursor does nothing" bug.
            if mode == "cursor" and time.time() - self.cursor_ts > 3.0 \
                    and time.time() - self.last_kwin_check > 3.0:
                self.last_kwin_check = time.time()
                print("cursor stale, reloading KWin script", flush=True)
                self._kwin_cursor()
            STATE.parent.mkdir(parents=True, exist_ok=True)
            STATE.write_text(json.dumps({"mode": mode, "active": self.active, "media_gate": cfg.get("media_gate", False), "cursor": self.cursor, "debug": self.debug}))
            if self.active:
                try:
                    colors = {"screen": self.screen_colors, "music": self.music_colors,
                              "cursor": self.cursor_colors}[mode]()
                    self.push(gid, colors, transition=2 if mode == "screen" else 1)
                except Exception as e:
                    print("sync error", e, flush=True); time.sleep(1)
            # Screen keeps its proven cadence; cursor/music need to feel live.
            time.sleep(0.18 if mode in ("cursor", "music")
                       else float(cfg.get("interval", 0.35)))
        if self.active: self.restore()
    def _dbus(self):
        try:
            import dbus, dbus.service
            from dbus.mainloop.glib import DBusGMainLoop
            from gi.repository import GLib
            DBusGMainLoop(set_as_default=True)
            bus = dbus.SessionBus()
            sync = self
            class Obj(dbus.service.Object):
                @dbus.service.method("org.huesync.Cursor", in_signature="ii")
                def Cursor(self, x, y):
                    sync.cursor = (int(x), int(y)); sync.cursor_ts = time.time()
            name = dbus.service.BusName("org.huesync.Daemon", bus)
            Obj(bus, "/org/huesync/Daemon")
            GLib.MainLoop().run()
        except Exception as e:
            print("dbus cursor unavailable", e, flush=True)
    def _kwin_cursor(self):
        script = Path("/tmp/hue-sync-cursor.js")
        script.write_text(
            "var huesyncTimer=new QTimer();huesyncTimer.interval=150;"
            "huesyncTimer.timeout.connect(function(){"
            "var p=workspace.cursorPos;"
            "callDBus('org.huesync.Daemon','/org/huesync/Daemon','org.huesync.Cursor','Cursor',p.x,p.y);});"
            "huesyncTimer.start();")
        env = dict(os.environ, XDG_RUNTIME_DIR="/run/user/1000",
                   DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/1000/bus")
        try:
            subprocess.run(["qdbus6", "org.kde.KWin", "/Scripting", "unloadScript", "huesync"],
                           env=env, capture_output=True, timeout=5)
            subprocess.run(["qdbus6", "org.kde.KWin", "/Scripting", "loadScript", str(script), "huesync"],
                           env=env, capture_output=True, timeout=5)
            subprocess.run(["qdbus6", "org.kde.KWin", "/Scripting", "start"],
                           env=env, capture_output=True, timeout=5)
        except Exception as e:
            print("kwin cursor script failed", e, flush=True)

def ctl(args):
    cfg = load_cfg()
    if args[:1] == ["set"] and len(args) == 3:
        k, v = args[1], args[2]
        if k == "mode": cfg["mode"] = v
        elif k == "media_gate": cfg["media_gate"] = v in ("on", "true", "1")
        elif k == "group_id": cfg["group_id"] = v
        elif k == "autostart":
            subprocess.run(["systemctl", "--user", "enable" if v == "on" else "disable", "hue-sync.service"])
            print("autostart", v); return
        save_cfg(cfg); print(k, "=", cfg.get(k)); return
    if args[:1] == ["status"]:
        print(json.dumps({"config": cfg,
              "state": json.loads(STATE.read_text()) if STATE.exists() else None,
              "autostart": subprocess.run(["systemctl", "--user", "is-enabled", "hue-sync.service"],
                                          capture_output=True, text=True).stdout.strip()}))
        return
    print("usage: hue-syncctl set mode screen|music|cursor|off | set media_gate on|off | set autostart on|off | status")

if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "daemon": Sync().run()
    else: ctl(sys.argv[1:])
