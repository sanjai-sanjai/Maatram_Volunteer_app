#!/usr/bin/env python3
"""Voice-over booklets for real people to record the game's lines, one PDF per group:
the Maatram team, the volunteer, and everyone else. Also writes content/<game>/recordings.json,
which says which game voice file each recording label (PAR_01, VOLF_12, ...) becomes.

  python tools/voiceover/make.py <folder with photos> <output folder>
  node tools/voiceover/print.mjs <output folder>        (turns the HTML into PDF with Chrome)

Photos are looked up as <Name>.png/.jpg in the photo folder; a person without one gets their initial."""
import base64, html, io, json, os, sys
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lines import ORDER, SCENES, T, D, scene  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.path.dirname(os.path.dirname(HERE))
GAME = 'school_visit'
PHOTOS, OUT = sys.argv[1], sys.argv[2]
FONTS = os.environ.get('FONTS') or os.path.join(os.path.dirname(ENGINE), 'assets', 'fonts')
LOGO = os.environ.get('LOGO') or os.path.join(os.path.dirname(ENGINE), 'assets', 'public', 'admin', 'maatram-logo-full.png')
L = json.load(open(os.path.join(ENGINE, 'content', GAME, 'script.json'), encoding='utf8'))['lines']
assert sorted(ORDER) == sorted(L), set(ORDER) ^ set(L)
assert set(D) == set(L), set(D) ^ set(L)

TEAM = [
    dict(code='PAR', name='Pargunan', who='leader', role='Maatram Team Leader', img='leader',
         brief="You lead the Maatram team. You welcome the volunteer at the school gate, hand over the pendrive with the presentation, help in the Headmaster's office, correct a wrong answer kindly, and close the visit with pride.",
         voice=('Friendly team leader: warm, confident and encouraging, like an elder brother guiding a junior.', 'அனுபவம் உள்ள அண்ணன் போல — அன்பாக, தன்னம்பிக்கையுடன், ஊக்கப்படுத்தும் குரலில்.')),
    dict(code='SAN', name='Sanjay', who='member1', role='Maatram Team Member', img='member1',
         brief="You explain why correct information matters, reassure the volunteer about the pendrive, show the way to the Headmaster's office, and correct two wrong answers in class.",
         voice=('Calm and practical: clear, correct guidance.', 'அமைதியாக, தெளிவாக, சரியான தகவலை நிதானமாகச் சொல்பவர்.')),
    dict(code='VAI', name='Vaitheeswari', who='member2', role='Maatram Team Member', img='member2',
         brief='You support the volunteer when they feel nervous, help them introduce Maatram to the Headmaster, gently correct wrong answers in class, and praise them at the end.',
         voice=('Caring and supportive: gentle, even when correcting.', 'அக்கறையுள்ள அக்கா போல — மென்மையாக, ஆதரவாக.')),
    dict(code='SWA', name='Swathi', who='member3', role='Maatram Team Member', img='member3',
         brief='You keep the team together when the volunteer runs ahead, and you help the volunteer guide a student who is unsure which course to choose.',
         voice=('Friendly and alert: keeps everyone together.', 'நட்பாக, சுறுசுறுப்பாக — குழுவை ஒன்றாக வைத்திருப்பவர்.')),
]
VOL = dict(code='VOL', name='Volunteer', who='player', role="The player's character", img='player_f',
           brief="You are the hero of the game: a college student on their first school visit. You meet the team, ask the Headmaster for permission, present ten slides to Class 12 and answer the students' questions.",
           voice=('Friendly, sincere college student: a little nervous at first, confident by the end.', 'முதல் முறையாக school visit செல்லும் கல்லூரி மாணவர் — ஆரம்பத்தில் கொஞ்சம் தயக்கம், முடிவில் நம்பிக்கை.'))
OTHERS = [
    dict(code='NAR', name='Narrator', who='narrator', role='Story voice, not seen on screen', img='aerial', wide=True,
         brief='You open the game, give short guidance for each task, and tell the "one year later" story at the end.',
         voice=('Calm storyteller: warm, slow and full of feeling. Any voice, male or female.', 'கதை சொல்பவர் — அமைதியாக, நிதானமாக, உணர்வுடன். ஆண் அல்லது பெண் குரல் — எதுவாக இருந்தாலும் சரி.')),
    dict(code='HM', name='Headmaster', who='hm', role='Headmaster of the school', img='hm',
         brief='You meet the Maatram team in your office, ask why they have come, and give permission for the session.',
         voice=('Senior, dignified and kind; speaks slowly. Male voice.', 'மூத்தவர், கம்பீரமானவர், ஆனால் அன்பானவர் — மெதுவாகப் பேசுபவர். ஆண் குரல்.')),
    dict(code='TEA', name='Class Teacher', who='teacher', role='Class Teacher of 12-B', img='teacher',
         brief='You welcome the team into your class, ask the students to listen, and thank the team at the end.',
         voice=('Warm class teacher: kind, but in charge of the class. Female voice.', 'அன்பான வகுப்பாசிரியர் — மாணவர்களை அன்போடு வழிநடத்துபவர். பெண் குரல்.')),
    dict(code='ST1', name='Student 1', who='girl', role='Student · girl', img='girl', student=True,
         brief='Worried about money problems at home.', voice=('Girl of about 17: worried, then relieved.', 'சுமார் 17 வயது மாணவி — முதலில் கவலை, பிறகு நிம்மதி.')),
    dict(code='ST2', name='Student 2', who='boy', role='Student · boy', img='boy', student=True,
         brief='Asks whether students have to pay to apply.', voice=('Boy of about 17: curious and direct.', 'சுமார் 17 வயது மாணவன் — ஆர்வமாக, நேரடியாகக் கேட்பவன்.')),
    dict(code='ST3', name='Student 3', who='girl2', role='Student · girl', img='girl2', student=True,
         brief='Asks whether applying means a sure seat.', voice=('Girl of about 17: hopeful.', 'சுமார் 17 வயது மாணவி — நம்பிக்கையுடன் கேட்பவள்.')),
    dict(code='ST4', name='Student 4', who='boy2', role='Student · boy', img='boy2', student=True,
         brief='Not sure which course to choose.', voice=('Boy of about 17: confused, looking for advice.', 'சுமார் 17 வயது மாணவன் — குழப்பத்துடன் ஆலோசனை கேட்பவன்.')),
    dict(code='ST5', name='Student 5', who='girl3', role='Student · girl', img='girl3', student=True,
         brief='Afraid she cannot achieve anything.', voice=('Girl of about 17: shy and scared, then confident.', 'சுமார் 17 வயது மாணவி — பயம், பிறகு தன்னம்பிக்கை.')),
    dict(code='CLS', name='Whole class', who='class', role='All the students together', img='classroom', student=True, wide=True,
         brief='The class greets the team together. Best recorded by 4 to 6 people speaking at once (boys and girls).',
         voice=('Students together: loud, cheerful, a little sing-song, like a real class greeting.', 'எல்லா மாணவர்களும் ஒன்றாக — சத்தமாக, உற்சாகமாக, பள்ளியில் வணக்கம் சொல்வது போல.')),
]

esc = html.escape


def data_uri(path, size=None, box=None, q=86):
    im = Image.open(path).convert('RGB')
    if box: im = im.crop(box)
    if size: im.thumbnail((size, size), Image.LANCZOS)
    b = io.BytesIO(); im.save(b, 'JPEG', quality=q)
    return 'data:image/jpeg;base64,' + base64.b64encode(b.getvalue()).decode()


def png_uri(path):
    return 'data:image/png;base64,' + base64.b64encode(open(path, 'rb').read()).decode()


def game_img(name, size=420): return data_uri(os.path.join(HERE, 'img', name + '.jpg'), size)


CROPS = {'Pargunan': (.23, 0, .53), 'Sanjay': (.16, .05, .65), 'Vaitheeswari': (.16, .07, .65)}


def photo(name):
    for ext in ('.png', '.jpg', '.jpeg', '.webp'):
        p = os.path.join(PHOTOS, name + ext)
        if os.path.exists(p):
            im = Image.open(p); w, h = im.size
            # head and shoulders, as fractions of the picture (left, top, size); others get the middle square
            x, y, s = CROPS.get(name, (.1, .05, .8))
            return data_uri(p, 520, (int(x * w), int(y * h), int((x + s) * w), int((y + s) * h)))
    return None


# ---------- who says what ----------
def items_for(who):
    return [i for i in ORDER if L[i]['who'] == who]


def label(code, n): return f'{code}_{n:02d}'


files = {}
for p in TEAM + OTHERS:
    p['items'] = items_for(p['who'])
    for n, i in enumerate(p['items'], 1): files[label(p['code'], n)] = i
VOL['items'] = items_for('player')
for n, i in enumerate(VOL['items'], 1):
    files[label('VOLM', n)] = i + '-m'; files[label('VOLF', n)] = i + '-f'
assert len(files) == 188, len(files)

# ---------- pieces of the page ----------
FONT_CSS = ''.join(f"@font-face{{font-family:Poppins;font-weight:{w};src:url('file:///{os.path.join(FONTS, f).replace(os.sep, '/')}')}}"
                   for w, f in [(400, 'Poppins-Regular.ttf'), (500, 'Poppins-Medium.ttf'), (600, 'Poppins-SemiBold.ttf'), (700, 'Poppins-Bold.ttf'), (800, 'Poppins-ExtraBold.ttf')])
FONT_CSS += f"@font-face{{font-family:Poppins;font-style:italic;font-weight:400;src:url('file:///{os.path.join(FONTS, 'Poppins-Italic.ttf').replace(os.sep, '/')}')}}"

CSS = FONT_CSS + """
@page{size:A4;margin:15mm 14mm 17mm;
  @bottom-left{content:"School Visit Awareness Game  ·  Voice-over script  ·  Team Gamified Guru's";font-family:Poppins,'Segoe UI',Arial,sans-serif;font-size:7.5pt;font-weight:500;color:#8A909B}
  @bottom-right{content:"Page " counter(page) " of " counter(pages);font-family:Poppins,'Segoe UI',Arial,sans-serif;font-size:7.5pt;font-weight:600;color:#8A909B}}
@page full{margin:0;@bottom-left{content:none}@bottom-right{content:none}}
*{box-sizing:border-box;margin:0;padding:0}
html{-webkit-print-color-adjust:exact;print-color-adjust:exact}
body{font-family:Poppins,'Nirmala UI',sans-serif;color:#12141B;font-size:9.5pt;line-height:1.45}
.ta,.kp,.tam{font-family:'Nirmala UI',Poppins,sans-serif}
.full{page:full;width:210mm;height:297mm;position:relative;overflow:hidden;break-after:page;background:#FFFAEE}
.inner{padding:14mm 15mm 10mm}
/* cover */
.hero{position:absolute;inset:0 0 auto 0;height:172mm;background-size:cover;background-position:center}
.hero:after{content:"";position:absolute;inset:0;background:linear-gradient(180deg,rgba(8,9,13,.10) 0%,rgba(8,9,13,0) 45%,rgba(255,250,238,.85) 88%,#FFFAEE 100%)}
.logo{position:absolute;top:12mm;left:14mm;background:#fff;border-radius:5mm;padding:3.2mm 5mm;box-shadow:0 2mm 6mm rgba(0,0,0,.18);z-index:2}
.logo img{height:17mm;display:block}
.chips{position:absolute;top:14mm;right:14mm;display:flex;flex-direction:column;align-items:flex-end;gap:2mm;z-index:2}
.chip{background:rgba(18,20,27,.82);color:#FFE36B;font:600 8pt Poppins;padding:1.6mm 3.6mm;border-radius:99px;letter-spacing:.02em}
.ctitle{position:absolute;left:15mm;right:15mm;top:142mm;z-index:2}
.kicker{font:700 8.5pt Poppins;letter-spacing:.14em;color:#D99A00;text-transform:uppercase}
.h1{font:800 31pt/1.08 Poppins;margin-top:2mm;color:#08090D}
.h1 .hl{background:linear-gradient(180deg,transparent 58%,#FEC802 58%,#FEC802 90%,transparent 90%);padding:0 1mm}
.tsub{font-size:13pt;font-weight:700;color:#273653;margin-top:2.5mm}
.for{margin-top:6mm;background:#fff;border:1px solid #ECEEF2;border-radius:5mm;padding:4.5mm 5.5mm;box-shadow:0 1.5mm 5mm rgba(18,20,27,.06)}
.for h4{font:700 8pt Poppins;letter-spacing:.12em;color:#8A909B;text-transform:uppercase;margin-bottom:2.5mm}
.faces{display:flex;gap:5mm;flex-wrap:wrap}
.face{display:flex;align-items:center;gap:2.5mm;font-weight:600;font-size:10pt}
.face img,.face .ini{width:11mm;height:11mm;border-radius:50%;object-fit:cover;border:.6mm solid #FEC802}
.cstats{display:flex;gap:4mm;margin-top:4mm}.cstats div{flex:1;background:#12141B0a;border-radius:4mm;padding:3mm 4mm;font-size:8.5pt;color:#626B7B}.cstats b{display:block;font:800 17pt/1.1 Poppins;color:#12141B}
.band{position:absolute;left:0;right:0;bottom:0;background:#12141B;color:#fff;padding:7mm 15mm 8mm;display:flex;justify-content:space-between;align-items:flex-end;gap:8mm}
.band .team{font:800 19pt Poppins;color:#FEC802;line-height:1.1}
.band .team small{display:block;font:600 7.5pt Poppins;color:#ffffffaa;letter-spacing:.14em;text-transform:uppercase;margin-bottom:1mm}
.band .ps{max-width:100mm;text-align:right;font-size:8.5pt;color:#ffffffcc}
.band .ps b{display:block;color:#fff;font-size:10.5pt;line-height:1.3;margin-top:.8mm}
/* text pages */
h2{font:800 19pt/1.15 Poppins;margin-bottom:1.5mm}
h2 .y{color:#D99A00}
.lead{font-size:10.5pt;color:#273653;margin-bottom:5mm}
p{margin-bottom:2.6mm}
.tam{color:#273653;font-size:10pt}
.cols{display:grid;grid-template-columns:1fr 1fr;gap:5mm}
.panel{background:#fff;border:1px solid #ECEEF2;border-radius:4mm;padding:4mm 4.5mm}
.panel h3{font:700 11pt Poppins;margin-bottom:2mm;display:flex;align-items:center;gap:2mm}
.req{background:linear-gradient(135deg,#FFE45E,#FEC400);border-radius:5mm;padding:5.5mm 6.5mm;margin:5mm 0;position:relative}
.req .q{font:800 30pt/1 Poppins;position:absolute;right:5mm;top:2mm;color:#12141B22}
.req b.t{display:block;font:800 9pt Poppins;letter-spacing:.12em;text-transform:uppercase;margin-bottom:1.5mm}
.req p{font-size:11.5pt;font-weight:600;line-height:1.5;margin:0}
.hope{border-left:1.2mm solid #FEC802;padding:1mm 0 1mm 4mm;font-size:10.5pt;font-style:italic;color:#273653}
ul.tick{list-style:none}
ul.tick li{position:relative;padding-left:6mm;margin-bottom:2mm}
ul.tick li:before{content:"";position:absolute;left:0;top:1.6mm;width:2.6mm;height:2.6mm;border-radius:50%;background:#FEC802}
ul.tick li .tam{display:block;font-size:8.1pt;color:#626B7B;line-height:1.35}
.panel ul.tick li{font-size:8.6pt;margin-bottom:1.1mm;line-height:1.38}
.steps{display:grid;grid-template-columns:repeat(4,1fr);gap:3.5mm;margin:3mm 0 4.5mm}
.step{background:#fff;border:1px solid #ECEEF2;border-radius:4mm;padding:3.2mm 3.2mm;position:relative}
.step i{font:800 15pt Poppins;font-style:normal;width:9mm;height:9mm;border-radius:50%;background:#12141B;color:#FEC802;display:flex;align-items:center;justify-content:center;margin-bottom:2mm}
.step>b{display:block;font-size:10pt;line-height:1.25;margin-bottom:1mm}
.step span{font-size:8.2pt;color:#626B7B;display:block;line-height:1.38}
.step .tam{font-size:8pt;margin-top:1mm;color:#273653;line-height:1.35}
.consent{background:#F0F1FF;border-radius:4mm;padding:4mm 5mm;font-size:8.8pt;color:#273653;margin-top:4mm}
.note{background:#FFF3C6;border-radius:3mm;padding:3mm 4mm;font-size:9pt;margin:3mm 0}
.anno{display:grid;grid-template-columns:1fr 58mm;gap:5mm;align-items:center}
.anno .card .ta{font-size:11pt}
.anno ol{list-style:none;font-size:8.8pt}
.anno ol li{display:flex;gap:2mm;margin-bottom:2.2mm}
.anno ol li i,.mk{font:800 7.5pt Poppins;font-style:normal;flex:0 0 4.6mm;width:4.6mm;height:4.6mm;border-radius:50%;background:#E53935;color:#fff;display:inline-flex;align-items:center;justify-content:center}
.mk{position:absolute;z-index:2}
/* overview */
.grid2{display:grid;grid-template-columns:1fr 1fr;gap:5mm}
.grid3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:4mm}
.who{background:#fff;border:1px solid #ECEEF2;border-radius:5mm;padding:4.5mm;display:flex;gap:4mm;align-items:center;break-inside:avoid}
.who .pic{position:relative;flex:0 0 auto}
.who .pic img.p,.who .pic .ini{width:26mm;height:26mm;border-radius:50%;object-fit:cover;border:1mm solid #FEC802}
.who .pic img.g{position:absolute;right:-3mm;bottom:-2mm;width:12mm;height:12mm;border-radius:50%;border:.7mm solid #fff;object-fit:cover;box-shadow:0 .5mm 2mm rgba(0,0,0,.25)}
.who b{font:800 13pt Poppins;display:block;line-height:1.2}
.who .r{font-size:8.5pt;color:#626B7B}
.who .n{display:inline-block;margin-top:1.5mm;background:#12141B;color:#FEC802;font:700 8.5pt Poppins;padding:.8mm 3mm;border-radius:99px}
.who .lb{display:block;font:600 8pt Consolas,monospace;color:#273653;margin-top:1.2mm}
.who .pic .ini{font-size:30pt}.who.small .pic .ini{font-size:22pt}
.ini{display:flex;align-items:center;justify-content:center;background:linear-gradient(135deg,#FFE45E,#FEC400);font:800 15pt Poppins;color:#12141B}
.who.small .pic img.p,.who.small .pic .ini{width:19mm;height:19mm}
.who.small b{font-size:11pt}
/* person header */
.person{break-before:page;background:linear-gradient(135deg,#12141B 0%,#273653 100%);color:#fff;border-radius:6mm;padding:6mm 6mm 5mm;display:grid;grid-template-columns:44mm 1fr;gap:6mm;margin-bottom:3mm;position:relative;overflow:hidden;break-inside:avoid}
.person.cont{break-before:auto;margin-top:7mm}
.person:after{content:"";position:absolute;right:-18mm;top:-18mm;width:60mm;height:60mm;border-radius:50%;background:radial-gradient(circle,#FEC80233,transparent 70%)}
.person .pic{position:relative;width:42mm;height:42mm}
.person .pic img.p,.person .pic .ini{width:42mm;height:42mm;border-radius:50%;object-fit:cover;border:1.4mm solid #FEC802;font-size:40pt}
.person .pic img.p.wide{border-radius:5mm}
.person .pic .gw{position:absolute;right:-4mm;bottom:-3mm;text-align:center}
.person .pic .gw img{width:20mm;height:20mm;border-radius:50%;border:1mm solid #fff;object-fit:cover;display:block;box-shadow:0 1mm 3mm rgba(0,0,0,.4)}
.person .pic .gw small{display:block;font:600 6.3pt Poppins;color:#FFE36B;margin-top:.6mm;letter-spacing:.04em}
.person .k{font:700 7.5pt Poppins;letter-spacing:.14em;text-transform:uppercase;color:#FFE36B}
.person .nm{font:800 23pt/1.1 Poppins;margin:.3mm 0 .8mm}
.person .rl{display:inline-block;background:#FEC802;color:#12141B;font:700 8.5pt Poppins;padding:.8mm 3.2mm;border-radius:99px}
.person .br{font-size:8.6pt;color:#ffffffd9;margin:2mm 0}
.person .st{display:flex;gap:3mm;flex-wrap:wrap;margin-bottom:2mm}
.person .st div{background:#ffffff14;border:1px solid #ffffff22;border-radius:3mm;padding:1.6mm 3mm;font-size:8pt;color:#ffffffbb}
.person .st b{display:block;font:800 13pt Poppins;color:#fff;line-height:1.15}
.person .st div.rec{min-width:52mm}.person .st .ln{display:block;height:5.5mm;border-bottom:1px dashed #ffffffaa;margin-bottom:.8mm}
.person .vd{background:#ffffff10;border-left:1mm solid #FEC802;border-radius:0 3mm 3mm 0;padding:2mm 3mm;font-size:8.6pt}
.person .vd .tam{color:#FFE36B;font-size:9pt;display:block;margin-top:.6mm}
.keep{break-inside:avoid}
.mini{break-before:auto;margin-top:5mm;padding:4.5mm 5mm;grid-template-columns:28mm 1fr;gap:5mm}
.mini .pic,.mini .pic img.p,.mini .pic .ini{width:27mm!important;height:27mm!important}
.mini .nm{font-size:17pt}
/* scene heading and cards */
.scene{display:flex;align-items:baseline;gap:3mm;margin:3.5mm 0 2.2mm;break-after:avoid;border-bottom:1.5px solid #E6E2D8;padding-bottom:1.2mm}
.scene b{font:800 10.5pt Poppins;color:#12141B}
.scene span{font-family:'Nirmala UI';font-size:9pt;color:#D99A00;font-weight:600}
.card{background:#fff;border:1px solid #ECEEF2;border-left:1.4mm solid #FEC802;border-radius:3.5mm;padding:2.3mm 3.6mm 2.5mm;margin-bottom:2.3mm;break-inside:avoid;position:relative}
.card.wrong{border-left-color:#E53935}
.r1{display:flex;align-items:center;gap:2.4mm;flex-wrap:wrap}
.no{font:800 8.5pt Poppins;background:#12141B;color:#FEC802;border-radius:2mm;padding:.3mm 2.2mm;min-width:7mm;text-align:center}
.save{display:inline-flex;align-items:center;gap:1.6mm;background:#FFF3C6;border:1px dashed #D99A00;border-radius:2mm;padding:.4mm 2.4mm}
.save small{font:700 6.5pt Poppins;letter-spacing:.08em;color:#D99A00;text-transform:uppercase}
.save b{font:700 10.5pt Consolas,'Courier New',monospace;color:#12141B;letter-spacing:.02em}
.sit{font-size:8.2pt;color:#626B7B;flex:1;min-width:40mm}
.tickbox{width:5mm;height:5mm;border:.45mm solid #8A909B;border-radius:1.2mm;margin-left:auto;flex:0 0 auto}
.badge{font:700 7pt Poppins;font-style:normal;background:#FDECEA;color:#C62828;border-radius:99px;padding:.3mm 2.4mm;margin-left:1.5mm;white-space:nowrap}
.ta{font-size:12.5pt;line-height:1.52;font-weight:600;margin:1.4mm 0 .4mm;color:#08090D}
.en{font-size:8.8pt;color:#626B7B;font-style:italic}
.tone{margin-top:1.4mm;background:#FFFAEE;border-radius:2.4mm;padding:1.4mm 2.8mm;display:grid;grid-template-columns:auto 1fr;gap:3mm;align-items:baseline}
.tone .tn{font:700 8.6pt Poppins;color:#D99A00;max-width:52mm}
.tone .kp{font-size:9.2pt;color:#273653}
.tone .kp b{font-weight:700;color:#12141B}
/* checklist */
table{width:100%;border-collapse:collapse;font-size:7.8pt}
th{text-align:left;font:700 7.5pt Poppins;letter-spacing:.06em;text-transform:uppercase;color:#8A909B;border-bottom:1.5px solid #12141B;padding:1.5mm 2mm}
td{border-bottom:1px solid #ECEEF2;padding:.75mm 2mm;vertical-align:top}
td.l{font:700 8.6pt Consolas,monospace;white-space:nowrap}
td.c{width:7mm}
td.c span{display:inline-block;width:3.8mm;height:3.8mm;border:.4mm solid #8A909B;border-radius:1mm}
tr{break-inside:avoid}
.sect{break-before:page}
.thanks{margin-top:5mm;background:#12141B;color:#fff;border-radius:5mm;padding:6mm 7mm;display:flex;gap:6mm;align-items:center;break-inside:avoid}
.thanks b{font:800 15pt Poppins;color:#FEC802;display:block}
.thanks img{height:15mm;background:#fff;border-radius:3mm;padding:2mm 3mm}
"""

logo = png_uri(LOGO)


def ini(name, cls='ini'): return f'<div class="{cls}">{esc(name[0])}</div>'


def pic_html(p, size_cls='p'):
    ph = photo(p['name']) if p.get('real') else None
    if ph: return f'<img class="{size_cls}" src="{ph}">'
    if p.get('real'): return ini(p['name'])
    return f'<img class="{size_cls}{" wide" if p.get("wide") else ""}" src="{game_img(p["img"], 520)}">'


def cover(kind, title2, tamil, who_html, hero, stats=()):
    return f"""<section class="full">
 <div class="hero" style="background-image:url('{game_img(hero, 1440)}')"></div>
 <div class="logo"><img src="{logo}"></div>
 <div class="chips"><span class="chip">Maatram HackForge 2026–27</span><span class="chip">Problem statement MH26-02</span></div>
 <div class="ctitle">
  <div class="kicker">Volunteer Adventures · School Visit: The Journey of Hope</div>
  <div class="h1">School Visit Awareness Game<br><span class="hl">Voice Over</span> Script</div>
  <div class="tsub">{esc(title2)} <span class="tam" style="font-size:12pt;color:#D99A00">· {esc(tamil)}</span></div>
  <div class="for"><h4>This booklet is for</h4><div class="faces">{who_html}</div></div>
  <div class="cstats">{''.join(f'<div><b>{a}</b>{esc(b)}</div>' for a, b in stats)}</div>
 </div>
 <div class="band"><div class="team"><small>Team</small>Gamified Guru's</div>
  <div class="ps">Our problem statement<b>Volunteering Gamification Portal for the Maatram Community</b></div></div>
</section>"""


def about(kind):
    req = """<div class="req"><span class="q">”</span><b class="t">Our request to you</b>
<p>We request you to record this and send it as soon as possible, so that we can develop the game faster. After developing, we will connect in a meet and show you the result of your voice-over work in the game.</p></div>""" if kind == 'team' else """<div class="req"><span class="q">”</span><b class="t">Our request to you</b>
<p>Please record your lines and send them to us as soon as you can, so that we can finish the game faster. Once it is ready, we will show you how your voice sounds in the game.</p></div>"""
    return f"""<section class="full"><div class="inner">
<div class="kicker">Why we need your voice</div>
<h2>About this <span class="y">project</span></h2>
<p class="lead">We are <b>Team Gamified Guru's</b>, taking part in <b>Maatram HackForge 2026–27</b> with the problem statement
<b>MH26-02 · Volunteering Gamification Portal for the Maatram Community</b>.</p>
<div class="cols">
 <div>
  <p>As part of it we built <b>Volunteer Adventures – School Visit: The Journey of Hope</b>, a 3D game inside our volunteer app. A new volunteer plays through a real school visit:</p>
  <ul class="tick">
   <li>meeting the Maatram team at the school gate,</li>
   <li>asking the Headmaster for permission,</li>
   <li>presenting ten slides about higher education and Maatram Foundation to Class 12,</li>
   <li>answering students' questions the right way (no false promises, never asking for money),</li>
   <li>and seeing, one year later, how one session can change a student's future.</li>
  </ul>
  <p class="tam">இந்த விளையாட்டில், புதிய volunteer ஒருவர் பள்ளிக்குச் சென்று awareness session நடத்துவது எப்படி என்று விளையாடிக் கற்றுக்கொள்கிறார்.</p>
 </div>
 <div class="panel">
  <h3>🎙️ Why real voices?</h3>
  <p>Every line in the game is spoken in Tamil. Right now those voices are <b>computer-made placeholders</b>. We want the game to sound like the real Maatram community.</p>
  <ul class="tick">
   <li>Volunteers learn better from warm, real voices they can relate to.</li>
   <li>Your recordings replace the computer voices: the character will speak in <b>your</b> voice.</li>
   <li>It shows how Maatram's own people guide a new volunteer.</li>
  </ul>
  <p class="tam">அதில் வரும் குரல்கள் உண்மையான Maatram மனிதர்களின் குரலாக இருக்க வேண்டும் என்பது எங்கள் ஆசை.</p>
 </div>
</div>
{req}
<p class="hope">This is our hackathon project, and we hope that after this we can work together and implement it in real time for Maatram volunteers.</p>
<div style="margin-top:7mm"><img src="{game_img('gate', 1440)}" style="width:100%;height:62mm;object-fit:cover;border-radius:5mm;display:block"></div>
<p style="font-size:8pt;color:#8A909B;margin-top:1.5mm">A picture from the game: the volunteer arrives at the school gate.</p>
</div></section>"""


def sample_card(kind):
    two = kind == 'vol'
    save = ('<span class="save"><small>Male</small><b>VOLM_01</b></span><span class="save"><small>Female</small><b>VOLF_01</b></span>' if two
            else f'<span class="save"><small>Save as</small><b>{"NAR_01" if kind == "nar" else "PAR_01"}</b></span>')
    i = {'vol': 'team.yes', 'nar': 'sky.1'}.get(kind, 'team.hi'); t = T[D[i][0]]
    return f"""<div class="card" style="margin:0">
<span class="mk" style="left:-2.3mm;top:-2.3mm">1</span><span class="mk" style="left:21mm;top:-2.3mm">2</span><span class="mk" style="right:-2.3mm;top:-2.3mm">6</span>
<div class="r1"><span class="no">1</span>{save}<span class="sit">{esc(D[i][1])}</span><span class="tickbox"></span></div>
<div class="ta" style="position:relative"><span class="mk" style="left:-6.5mm;top:1.4mm">3</span>{esc(L[i]['ta'])}</div>
<div class="en" style="position:relative"><span class="mk" style="left:-6.5mm;top:0">4</span>“{esc(L[i]['en'])}”</div>
<div class="tone" style="position:relative"><span class="mk" style="left:-6.5mm;top:1.2mm">5</span><span class="tn">({esc(t[0])})</span><span class="kp"><b>குறிப்பு:</b> {esc(t[1])}</span></div></div>"""


def howto(kind):
    two = kind == 'vol'
    lab = 'VOLM_01' if two else 'NAR_01' if kind == 'nar' else 'PAR_01'
    return f"""<section class="full"><div class="inner">
<div class="kicker">Before you start</div>
<h2>How to <span class="y">record</span></h2>
<div class="steps">
 <div class="step"><i>1</i><b>Find your page</b><span>Your name is at the top of your pages. Only those lines are yours.</span><div class="tam">உங்கள் பெயர் உள்ள பக்கத்தைப் பாருங்கள்.</div></div>
 <div class="step"><i>2</i><b>Record one line at a time</b><span>Use your phone's voice recorder. One line = one recording.</span><div class="tam">ஒரு வரிக்கு ஒரு recording.</div></div>
 <div class="step"><i>3</i><b>Name the file with its label</b><span>Use the label in the yellow box, e.g. <b>{lab}</b>.m4a</span><div class="tam">மஞ்சள் பெட்டியில் உள்ள பெயரையே file-க்கு வையுங்கள்.</div></div>
 <div class="step"><i>4</i><b>Send all files to us</b><span>On WhatsApp as <b>Document</b>, or in a Google Drive folder.</span><div class="tam">எல்லா files-ஐயும் ஒன்றாக அனுப்புங்கள்.</div></div>
</div>
<div class="cols">
 <div class="panel"><h3>✅ Recording tips</h3><ul class="tick">
  <li>Quiet room. Switch off the fan or AC and close the windows.<span class="tam">அமைதியான அறையில் பதிவு செய்யுங்கள்; fan / AC-ஐ அணைத்து விடுங்கள்.</span></li>
  <li>Hold the phone one hand-span (15–20 cm) from your mouth.<span class="tam">Phone-ஐ வாயிலிருந்து ஒரு சாண் தூரத்தில் வையுங்கள்.</span></li>
  <li>Leave one second of silence before and after the line.<span class="tam">வரிக்கு முன்னும் பின்னும் ஒரு வினாடி அமைதி விடுங்கள்.</span></li>
  <li>Speak as if you are really talking to the person, not reading.<span class="tam">படிப்பது போல இல்லாமல், உண்மையாகப் பேசுவது போல இயல்பாகச் சொல்லுங்கள்.</span></li>
  <li>Made a mistake? Record that line again and send only the best one.<span class="tam">தவறு வந்தால் மீண்டும் பதிவு செய்து, சிறந்ததை மட்டும் அனுப்புங்கள்.</span></li>
 </ul></div>
 <div class="panel"><h3>🗣️ How to speak</h3><ul class="tick">
  <li>Read the Tamil as written. It is spoken Tamil with some English words, the way volunteers really talk.<span class="tam">எழுதியிருப்பது போலவே பேச்சுத் தமிழில் சொல்லுங்கள்; English வார்த்தைகளை இயல்பாக உச்சரியுங்கள்.</span></li>
  <li>Follow the <b>tone in brackets</b> and the Tamil <b>குறிப்பு</b> under each line.<span class="tam">ஒவ்வொரு வரிக்கும் கீழே உள்ள tone மற்றும் குறிப்பைப் பின்பற்றுங்கள்.</span></li>
  <li>The English line is only the meaning. Do not record it.<span class="tam">English வரி அர்த்தத்துக்கு மட்டும்; அதைப் பதிவு செய்ய வேண்டாம்.</span></li>
  <li>No music or effects. Any format is fine: .m4a, .mp3, .wav. We clean and level the sound.<span class="tam">Music அல்லது effects சேர்க்க வேண்டாம்.</span></li>
 </ul></div>
</div>
<h3 style="font:700 11pt Poppins;margin:4mm 0 2.5mm">How to read a line</h3>
<div class="anno">
 <div style="padding-left:6mm">{sample_card(kind)}</div>
 <ol>
  <li><i>1</i><span>Line number in your list.</span></li>
  <li><i>2</i><span><b>Save as</b>: the file name for this recording{' (male or female voice)' if two else ''}.</span></li>
  <li><i>3</i><span>The Tamil line to speak.</span></li>
  <li><i>4</i><span>What it means in English (don't record).</span></li>
  <li><i>5</i><span>Tone in brackets, and <b>குறிப்பு</b>: how to say it.</span></li>
  <li><i>6</i><span>Tick the box when it is recorded.</span></li>
 </ol>
</div>
<div class="consent"><b>Your voice, your choice.</b> By sending your recordings you agree that Team Gamified Guru's may use your voice in this game for the Maatram HackForge project and its demos. If you ever want your voice removed, tell us and we will remove it.</div>
</div></section>"""


def card(i, n, saves):
    t = T[D[i][0]]; wrong = len(D[i]) > 2 and D[i][2] == 'wrong'
    sv = ''.join(f'<span class="save"><small>{esc(k)}</small><b>{esc(v)}</b></span>' for k, v in saves)
    bd = '<span class="badge">Wrong-answer choice · still record it</span>' if wrong else ''
    return f"""<div class="card{' wrong' if wrong else ''}"><div class="r1"><span class="no">{n}</span>{sv}<span class="sit">{esc(D[i][1])}</span><span class="tickbox"></span></div>
<div class="ta">{esc(L[i]['ta'])}</div><div class="en">“{esc(L[i]['en'])}” {bd}</div>
<div class="tone"><span class="tn">({esc(t[0])})</span><span class="kp"><b>குறிப்பு:</b> {esc(t[1])}</span></div></div>"""


def cards(p, saves_for):
    out, last = [], None
    for n, i in enumerate(p['items'], 1):
        s = scene(i)
        if s != last:
            sc = next(x for x in SCENES if x[0] == s); out.append(f'<div class="scene"><b>{esc(sc[1])}</b><span>{esc(sc[2])}</span></div>'); last = s
        out.append(card(i, n, saves_for(n)))
    return ''.join(out)


def header(p, count_html, cls=''):
    gw = f'<div class="gw"><img src="{game_img(p["alt"], 300)}"><small>{esc(p["altcap"])}</small></div>' if p.get('alt') else '' if not p.get('real') else f'<div class="gw"><img src="{game_img(p["img"], 300)}"><small>IN THE GAME</small></div>'
    return f"""<div class="person {cls}"><div class="pic">{pic_html(p)}{gw}</div><div>
<div class="k">{'Voice-over script for' if not p.get('student') else 'Voice'}</div><div class="nm">{esc(p['name'])}</div><span class="rl">{esc(p['role'])}</span>
<div class="br">{esc(p['brief'])}</div><div class="st">{count_html}</div>
<div class="vd"><b>Voice:</b> {esc(p['voice'][0])}<span class="tam">குரல்: {esc(p['voice'][1])}</span></div></div></div>"""


def stat(big, small): return f'<div><b>{big}</b>{small}</div>'


def thanks(text):
    return f'<div class="thanks"><img src="{logo}"><div><b>Thank you!</b>{text}</div></div>'


def page(title, body):
    return f'<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{esc(title)}</title><style>{CSS}</style></head><body>{body}</body></html>'


def checklist(rows, two=False):
    head = '<tr><th>#</th><th>Male</th><th>Female</th><th>Line (meaning)</th><th>M</th><th>F</th></tr>' if two else '<tr><th>Label</th><th>Speaker</th><th>Line (meaning)</th><th>Done</th></tr>'
    body = ''
    for r in rows:
        if two: body += f'<tr><td>{r[0]}</td><td class="l">{r[1]}</td><td class="l">{r[2]}</td><td>{esc(r[3])}</td><td class="c"><span></span></td><td class="c"><span></span></td></tr>'
        else: body += f'<tr><td class="l">{r[0]}</td><td>{esc(r[1])}</td><td>{esc(r[2])}</td><td class="c"><span></span></td></tr>'
    return f'<table>{head}{body}</table>'


def short(s, n=78): return s if len(s) <= n else s[:n - 1].rsplit(' ', 1)[0] + '…'


os.makedirs(os.path.join(OUT, '_build'), exist_ok=True)
built = []

# ---------- 1. Maatram team ----------
for p in TEAM: p['real'] = True
faces = ''.join(f'<div class="face">{pic_html(p)}{esc(p["name"])}</div>' for p in TEAM)
body = cover('team', 'For the Maatram team', 'Maatram குழுவுக்கான ஸ்கிரிப்ட்', faces, 'aerial', [(4, 'voices'), (sum(len(p['items']) for p in TEAM), 'recordings in all'), ('~1 min', 'per line, with a retake')]) + about('team') + howto('team')
grid = ''.join(f"""<div class="who"><div class="pic">{pic_html(p)}<img class="g" src="{game_img(p['img'], 200)}"></div><div><b>{esc(p['name'])}</b>
<span class="r">In the game: {esc(p['role'])}</span><br><span class="n">{len(p['items'])} recordings</span><span class="lb">{label(p['code'], 1)} → {label(p['code'], len(p['items']))}</span></div></div>""" for p in TEAM)
body += f"""<section><div class="kicker">Who speaks</div><h2>Your Maatram team <span class="y">in the game</span></h2>
<p class="lead">Four Maatram team members walk with the volunteer through the whole visit. Not everyone speaks in every scene: only the lines on your own pages are yours.
The small round picture shows your character in the game.</p><div class="grid2">{grid}</div>
<div class="note" style="margin-top:5mm"><b>Total for the team: {sum(len(p['items']) for p in TEAM)} recordings.</b> Each line is one file. When a team member corrects the volunteer, the game's camera turns to you while you speak.</div>
<img src="{game_img('aerial2', 1440)}" style="width:100%;height:96mm;object-fit:cover;border-radius:5mm;margin-top:5mm;display:block"></section>"""
for p in TEAM:
    n = len(p['items'])
    body += header(p, stat(n, 'recordings') + stat(f"{label(p['code'], 1)} → {label(p['code'], n)}", 'file names'))
    body += cards(p, lambda k, p=p: [('Save as', label(p['code'], k))])
rows = [(label(p['code'], n), p['name'], short(L[i]['en'])) for p in TEAM for n, i in enumerate(p['items'], 1)]
body += f'<section class="sect"><div class="kicker">For sending</div><h2>Checklist: <span class="y">all team recordings</span></h2><p class="lead">Name each file exactly like the label (for example <b>PAR_01.m4a</b>) and send them all together.</p>{checklist(rows)}'
body += thanks('<span>Your voice will guide every new volunteer who plays this game. We will connect in a meet and show you the result. — Team Gamified Guru\'s</span>') + '</section>'
built.append(('1 - Maatram Team - Voice Over Script', page('Maatram Team · Voice Over Script', body)))

# ---------- 2. Volunteer ----------
V = VOL
pm, pf = game_img('player_m', 300), game_img('player_f', 300)
faces = f'<div class="face"><img src="{pm}">Male volunteer voice</div><div class="face"><img src="{pf}">Female volunteer voice</div>'
body = cover('vol', 'For the volunteer voice', 'Volunteer குரலுக்கான ஸ்கிரிப்ட்', faces, 'gate', [(2, 'voices: male and female'), (len(V['items']), 'lines for each voice'), (2 * len(V['items']), 'recordings in all')]) + about('vol') + howto('vol')
n = len(V['items'])
body += f"""<section><div class="kicker">Who speaks</div><h2>The volunteer: <span class="y">two voices</span></h2>
<p class="lead">Players can choose to play as a male or a female volunteer, so every volunteer line is needed in <b>both</b> voices.
One person records all {n} lines in a male voice, and another records the same {n} lines in a female voice.</p>
<div class="grid2">
 <div class="who"><div class="pic"><img class="p" src="{pm}"></div><div><b>Male volunteer</b><span class="r">Students call him “Anna”</span><br><span class="n">{n} recordings</span><span class="lb">VOLM_01 → VOLM_{n:02d}</span></div></div>
 <div class="who"><div class="pic"><img class="p" src="{pf}"></div><div><b>Female volunteer</b><span class="r">Students call her “Akka”</span><br><span class="n">{n} recordings</span><span class="lb">VOLF_01 → VOLF_{n:02d}</span></div></div>
</div>
<div class="note" style="margin-top:5mm"><b>Male voice:</b> use the labels starting <b>VOLM</b>. <b>Female voice:</b> use the labels starting <b>VOLF</b>. The words are the same for both.</div>
<div class="note"><b>Answer choices:</b> in some scenes the player picks one of two or three answers. Record <b>all</b> of them, including the wrong ones (marked in red): the team corrects wrong answers in the game, and that is how new volunteers learn.</div>
<div class="note"><b>The presentation</b> (Scene 4) is the longest part: speak to a classroom of 12th-standard students, clearly and with energy. Take a short break between slides.</div>
<img src="{game_img('classroom', 1440)}" style="width:100%;height:62mm;object-fit:cover;border-radius:5mm;margin-top:4mm;display:block"></section>"""
V2 = dict(V, img='player_f', alt='player_m', altcap='FEMALE · MALE')
body += header(V2, stat(n, 'lines') + stat('× 2 voices', 'male and female') + stat(f'{2 * n}', 'recordings in all'))
body += cards(V, lambda k: [('Male', label('VOLM', k)), ('Female', label('VOLF', k))])
rows = [(k, label('VOLM', k), label('VOLF', k), short(L[i]['en'], 70)) for k, i in enumerate(V['items'], 1)]
body += f'<section class="sect"><div class="kicker">For sending</div><h2>Checklist: <span class="y">volunteer recordings</span></h2><p class="lead">Male voice files start with VOLM, female voice files with VOLF. Name each file exactly like its label.</p>{checklist(rows, True)}'
body += thanks('<span>Your voice is the voice of every new volunteer who plays the game. — Team Gamified Guru\'s</span>') + '</section>'
built.append(('2 - Volunteer - Voice Over Script', page('Volunteer · Voice Over Script', body)))

# ---------- 3. Everyone else ----------
faces = ''.join(f'<div class="face"><img src="{game_img(p["img"], 200)}">{esc(p["name"])}</div>' for p in OTHERS[:3]) + f'<div class="face"><img src="{game_img("girl3", 200)}">Students &amp; whole class</div>'
body = cover('others', 'Narrator, Headmaster, Class Teacher and Students', 'மற்ற கதாபாத்திரங்கள்', faces, 'aerial2', [(len(OTHERS), 'characters'), (sum(len(p['items']) for p in OTHERS), 'recordings in all'), ('~1 min', 'per line, with a retake')]) + about('others') + howto('others')
grid = ''.join(f"""<div class="who small"><div class="pic"><img class="p" src="{game_img(p['img'], 300)}"></div><div><b>{esc(p['name'])}</b><span class="r">{esc(p['role'])}</span><br>
<span class="n">{len(p['items'])} recording{'s' if len(p['items']) > 1 else ''}</span><span class="lb">{label(p['code'], 1)}{' → ' + label(p['code'], len(p['items'])) if len(p['items']) > 1 else ''}</span></div></div>""" for p in OTHERS)
body += f"""<section><div class="kicker">Who speaks</div><h2>The other <span class="y">characters</span></h2>
<p class="lead">Each character below needs one voice. One person may voice more than one character (for example two students) if the voices sound different.
Write the name of the person who records each part, so we can thank them in the game's credits.</p><div class="grid3">{grid}</div>
<div class="note" style="margin-top:5mm"><b>Total: {sum(len(p['items']) for p in OTHERS)} recordings.</b> The narrator is never seen; the others appear in the school. Students are in 12th standard, about 17 years old.</div></section>"""
for p in OTHERS:
    n = len(p['items'])
    st = stat(n, 'recording' + ('s' if n > 1 else '')) + stat(label(p['code'], 1) + (f' → {label(p["code"], n)}' if n > 1 else ''), 'file names') + '<div class="rec"><span class="ln"></span>recorded by (name)</div>'
    if p['code'] == 'ST1':
        body += '<section class="sect"><div class="kicker">Scene 5 · Students\' questions</div><h2>The <span class="y">students</span></h2><p class="lead">Five students ask the volunteer questions, and the whole class greets the team together. Speak like real 12th-standard students: simple, natural, a little shy.</p></section>'
    part = header(p, st, 'mini cont' if p.get('student') else '') + cards(p, lambda k, p=p: [('Save as', label(p['code'], k))])
    body += f'<div class="keep">{part}</div>' if p.get('student') else part
rows = [(label(p['code'], n), p['name'], short(L[i]['en'])) for p in OTHERS for n, i in enumerate(p['items'], 1)]
body += f'<section class="sect"><div class="kicker">For sending</div><h2>Checklist: <span class="y">all recordings</span></h2><p class="lead">Name each file exactly like the label (for example <b>HM_01.m4a</b>) and send them all together.</p>{checklist(rows)}'
body += thanks('<span>Every new Maatram volunteer who plays the game will hear your voice. — Team Gamified Guru\'s</span>') + '</section>'
built.append(('3 - Narrator, Headmaster, Teacher and Students - Voice Over Script', page('Other characters · Voice Over Script', body)))

# ---------- 4. the narrator alone ----------
N = OTHERS[0]; n = len(N['items'])
parts = [('Opening', 'தொடக்கம்', [i for i in N['items'] if i.startswith('sky.')], 'Over the drone shots of the school at the start. Slow and warm: you are welcoming the player into the story.'),
         ('Game guide', 'விளையாட்டு வழிகாட்டி', [i for i in N['items'] if i.startswith('g.')], 'Short lines that tell the player the next task. Clear and friendly, like a helpful guide; the last one celebrates the end.'),
         ('One year later', 'ஒரு வருடம் கழித்து', [i for i in N['items'] if i.startswith('yr.')], "The emotional ending: a student's journey after your session. Soft, slow and full of feeling, with small pauses.")]
assert sum(len(x[2]) for x in parts) == n
faces = f'<div class="face"><img src="{game_img("aerial", 200)}">Narrator (any voice, male or female)</div>'
body = cover('nar', 'For the Narrator', 'கதைசொல்லிக்கான ஸ்கிரிப்ட்', faces, 'aerial', [(1, 'voice'), (n, 'recordings'), ('~1 min', 'per line, with a retake')]) + about('nar') + howto('nar')
blocks = ''.join(f'<div class="panel" style="margin-bottom:4mm"><h3>{esc(a)} <span class="tam" style="font-size:10pt;color:#D99A00;font-weight:600">{esc(b)}</span>'
                 f'<span class="n" style="margin-left:auto;background:#12141B;color:#FEC802;font:700 8.5pt Poppins;padding:.8mm 3mm;border-radius:99px">{len(ids)} lines</span></h3><p style="margin:0">{esc(d)}</p></div>' for a, b, ids, d in parts)
body += f"""<section><div class="kicker">Your role</div><h2>The <span class="y">narrator</span></h2>
<p class="lead">The narrator is never seen on screen. Your voice opens the game, guides the player from task to task, and tells the moving "one year later" story at the end.
It can be a male or a female voice. There are {n} lines, saved as <b>NAR_01</b> to <b>NAR_{n:02d}</b>.</p>{blocks}
<div class="note"><b>Tip:</b> record the opening and the "one year later" lines in one sitting, so your voice sounds the same in both. Speak a little slower than normal conversation.</div>
<img src="{game_img('aerial2', 1440)}" style="width:100%;height:72mm;object-fit:cover;border-radius:5mm;margin-top:3mm;display:block"></section>"""
body += header(N, stat(n, 'recordings') + stat(f"{label('NAR', 1)} → {label('NAR', n)}", 'file names') + '<div class="rec"><span class="ln"></span>recorded by (name)</div>')
body += cards(N, lambda k: [('Save as', label('NAR', k))])
rows = [(label('NAR', k), 'Narrator', short(L[i]['en'])) for k, i in enumerate(N['items'], 1)]
body += f'<section class="sect"><div class="kicker">For sending</div><h2>Checklist: <span class="y">narrator recordings</span></h2><p class="lead">Name each file exactly like the label (for example <b>NAR_01.m4a</b>) and send them all together.</p>{checklist(rows)}'
body += thanks('<span>Your voice tells the story of every new Maatram volunteer who plays the game. — Team Gamified Guru\'s</span>') + '</section>'
built.append(('4 - Narrator - Voice Over Script', page('Narrator · Voice Over Script', body)))

for name, doc in built:
    open(os.path.join(OUT, '_build', name + '.html'), 'w', encoding='utf8').write(doc)

# ---------- which file each label becomes ----------
people = {p['code']: {'name': p['name'], 'character': p['who']} for p in TEAM + OTHERS}
people['VOLM'] = {'name': 'Volunteer (male voice)', 'character': 'player_m'}; people['VOLF'] = {'name': 'Volunteer (female voice)', 'character': 'player_f'}
json.dump({'game': GAME, 'about': 'Recording labels from the voice-over booklets (tools/voiceover) and the voice file each one becomes in packs/' + GAME + '/voice/<file>.m4a.',
           'people': people, 'files': files}, open(os.path.join(ENGINE, 'content', GAME, 'recordings.json'), 'w', encoding='utf8'), ensure_ascii=False, indent=1)
print(f'{len(built)} booklets, {len(files)} labels')
for p in TEAM + [VOL] + OTHERS: print(f"  {p['code']:4} {p['name']:16} {len(p['items'])}")
