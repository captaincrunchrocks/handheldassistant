"""Runs the display's own drawing code on a PC: python3 tests/screen/test_screen.py [out-dir]
Needs: pip install python-bidi arabic-reshaper pillow. Writes PNGs of what the panel should show."""
import ctypes, os, random, subprocess, sys, tempfile
import arabic_reshaper
from bidi.algorithm import get_display
from PIL import Image
here = os.path.dirname(os.path.abspath(__file__)); out = sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp()
so = os.path.join(tempfile.mkdtemp(), "s.so")
subprocess.check_call(["g++", "-std=c++17", "-Wall", "-Wextra", "-fsanitize=undefined", "-fno-sanitize-recover", "-shared", "-fPIC", os.path.join(here, "shim.cpp"), "-o", so])
L = ctypes.CDLL(so); L.pixels.restype = ctypes.POINTER(ctypes.c_uint8)
R = arabic_reshaper.ArabicReshaper({"delete_harakat": True, "support_ligatures": True, "ARABIC LIGATURE ALLAH": False,
  **{k: False for k in ("ARABIC LIGATURE LAM WITH MEEM INITIAL FORM",)}})
def ours(s):
    b = (ctypes.c_uint16 * 500)(); n = L.line(s.encode(), b); return "".join(map(chr, b[:n]))
def ref(s):
    return get_display(R.reshape(s))
cases = ["اطبع خمسين كتالوج", "مقابلة مع Ahmed الساعة 10:30", "Call أحمد about الفاتورة", "لا إله الأول الآن الإدارة لأ", "دفع 1,500 جنيه (نهائي)",
  "ابعت PDF v2 للمورد", "Meeting (اجتماع) at 4", "٢٥ كرتونة", "خصم 15% على iPhone 15", "شيء مسؤول بيئة", "پيتزا ڤيلا چاكيت", "مُدَرِّسٌ", "Send 50 to كريم", "3 قطع", "اتصل بـ Karim"]
bad = [s for s in cases if ours(s) != ref(s)]
for s in bad: print("DIFF", s, "\n ours", [hex(ord(c)) for c in ours(s)], "\n ref ", [hex(ord(c)) for c in ref(s)])
random.seed(1); W = ["اجتماع", "المورد", "لازم", "كتالوج", "على", "Ahmed", "PDF", "invoice", "25", "10:30", "٣٠", "3.5", "الأربعاء", "شؤون", "سماء"]; n = 0
for _ in range(4000):
    s = " ".join(random.choice(W) for _ in range(random.randint(1, 7)))
    if ours(s) != ref(s):
        n += 1
        if n < 4: print("DIFF", s, "\n ", ours(s), "\n ", ref(s))
print("Arabic joining and order:", len(cases) - len(bad), "of", len(cases), "phrases,", 4000 - n, "of 4000 random mixes match")
NX = ctypes.c_int()
def show(name, doc, text="Hold the remote button to talk", sub=None, flags=3, sec=0, at=0):
    o = L.screen(doc.encode(), text.encode(), sub and sub.encode(), flags, sec, at, ctypes.byref(NX))
    im = Image.frombytes("L", (648, 480), bytes(255 * v for v in L.pixels()[:648 * 480])); im.save(f"{out}/{name}.png")
    print(name, "ok" if not o else f"FAIL {o} pixels off the screen"); return o
D = "2026-12-2"
busy = "\n".join(["N 2026-12-27T08:10", "P متنساش عينات العميل - leave by 3:30",
  f"V {D}7T09:00 {D}7T09:30 Team standup", f"V {D}7T10:30 {D}7T12:00 اجتماع مع المورد الجديد", f"V {D}7T11:00 {D}7T12:30 Call with Ahmed about pricing",
  f"V {D}7T14:00 {D}7T15:00 Dentist", f"V {D}7T16:00 {D}7T18:30 مراجعة الكتالوج مع فريق التصميم والطباعة", f"V {D}7T20:45 {D}7T22:00 عشاء",
  f"V {D}8 - إجازة رسمية", f"V {D}8T07:30 {D}8T08:15 Gym", f"V {D}8T13:00 {D}8T13:30 غداء", f"V {D}8T13:30 {D}8T14:00 Bank transfer", f"V {D}8T21:30 - Late call US",
  f"V {D}9T09:30 {D}9T11:00 زيارة المصنع", f"V {D}9T12:00 {D}9T13:00 A", f"V {D}9T12:00 {D}9T13:00 B", f"V {D}9T12:15 {D}9T13:00 C", f"V {D}9T17:00 {D}9T18:00 Supplier call",
  "M 14", "T ! Send the price list\tToday", "T اطبع خمسين كتالوج للمعرض\tTomorrow", "T Call the landlord about the lease renewal before Thursday, and ask for a copy\tWed 30 Dec", "T ادفع فاتورة الكهرباء", "T Order PLA",
  "T ! راجع عقد Ahmed قبل التوقيع", "T Book flights", "T احجز ميعاد الدكتور", "T Update the website", "T Buy milk", "T Backup photos", "T اتصل بـ Karim", "T Renew domain", "T Clean printer",
  "S Sat 26 Dec 21:50\tخلي مصطفى مشتريات يسأل على سعر الكراتين الجديدة قبل يوم الخميس ويبعتلي الرد على الواتساب", "S Sat 26 Dec 19:04\tCheck the freezer room door seal, it was letting warm air in this morning",
  "S Meeting, Fri 25 Dec 11:00\t" + "Packaging review. " + "The team agreed on the new carton size and will test ten samples before the next order. " * 9, "S Thu 24 Dec 10:12\tفكرة: نعمل عينة صغيرة لـ Karim الأول"] + [f"S Wed 23 Dec 1{i}:00\tShort note number {i}" for i in range(6)])
f = show("busy", busy)
f += show("next3", busy, at=NX.value); f += NX.value != 0
f += show("tasks", busy, sec=1); at, seen = NX.value, [0]
while at: seen.append(at); f += show(f"tasks{len(seen)}", busy, sec=1, at=at); at = NX.value
print("task pages start at", seen); f += seen != sorted(set(seen)) or len(seen) < 2
f += show("notes", busy, sec=2); at, seen = NX.value, [0]
while at: seen.append(at); f += show(f"notes{len(seen)}", busy, sec=2, at=at); at = NX.value
print("note pages start at", seen); f += seen != sorted(set(seen)) or len(seen) < 2
L.pages.restype = ctypes.c_char_p
for sec, at, want in ((1, 0, 'page 1 / 2'), (2, 0, 'page 1 / 4'), (2, 3, 'page 3 / 4'), (2, 9, 'page 4 / 4')):
  got = L.pages(busy.encode(), sec, at).decode(); print('label', got); f += got != want
for t in ("Garden shed: the lights need their own switch, ask Karim about the cable", "أوضة الجنينة: النور محتاج مفتاح لوحده جنب الباب، اسأل كريم على السلك بكرة"):   # the hub's two lines are two lines here
  show("two-lines", f"N 2026-12-26T15:00\nM 0\nS Sat 26 Dec 21:50\t{t}", sec=2); rows = [any(not v for v in L.pixels()[y * 648 + 12:y * 648 + 636]) for y in range(480)]
  end = max(y for y in range(420) if rows[y]); print(len(t), "characters end at y =", end)
f += show("no-notes", "N 2026-12-26T15:00\nM 0", sec=2)
f += show("quiet", f"N 2026-12-26T15:00\nV {D}6T16:00 {D}6T17:00 Supplier call\nM 1\nT اطبع خمسين كتالوج")
f += show("empty", "N 2026-12-26T15:00\nM 0", "REC 02:10", None, 7)
f += show("update", busy, "Press KEY1 to install", "Update to 0.5.0 is ready")
f += show("old-sender", "D Sat 26 Dec\nP Dentist 4pm\nE 10:30  Supplier call\nT ! Buy milk\nT اشتري لبن")
for i in range(3000):                               # broken input must not crash or draw outside
    d = bytearray(busy.encode())
    for _ in range(random.randint(1, 30)): d[random.randrange(len(d))] = random.randrange(1, 256)
    L.screen(bytes(d), b"x", None, 3, random.randrange(3), random.choice([0, 3]), ctypes.byref(NX))
print("3000 damaged messages drawn without a crash")
# the lock screen: the padlock, a picture as the phone sends it, and damaged pictures (the padlock again)
import struct
def lock(name, pic, text="Hold the remote, say your code"):
    assert L.lockScreen(pic, len(pic), text.encode()) == 0, name
    px = bytes(L.pixels()[:648 * 480])
    Image.frombytes("L", (648, 480), bytes(255 * v for v in px)).save(f"{out}/{name}.png")
    return px
L.lockScreen.argtypes = [ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p]
empty = lock("lock", b"")
extra = os.environ.get("LOCK_PIC")
pic = open(extra, "rb").read() if extra else b"P1" + struct.pack("<HH", 624, 420) + bytes([0xF0, 0x0F] * 39) * 420
assert lock("lock-picture", pic) != empty
for broken in (pic[:-1], pic + b"x", b"P1" + struct.pack("<HH", 625, 420) + pic[6:], b"P1" + struct.pack("<HH", 0, 0), b"XX" + pic[2:]):
    assert lock("lock-bad", broken) == empty
print("lock screen ok")
sys.exit(bool(bad or n or f))
