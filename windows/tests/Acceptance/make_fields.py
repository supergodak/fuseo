"""「見つかった項目」の測定用の架空の書類を作る（すべて見本の値）。  uv run --with pillow python make_fields.py <dir>
書類 5 種 x 状態 3 通り（きれいな 200dpi・小さめ 150dpi・写真ふう=傾き 1.2 度とぼけと濃淡）。"""
import json, os, random, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import math
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
ALT = len(sys.argv) > 2   # 2 つ目の引数があれば、調整に使わない確認用（書体と値と傾きを替える）
SWAP = [('見本','例示'),('太郎','一郎'),('1985年4月1日','1971年11月10日'),('100-0001','810-0041'),('03-0000','06-1110'),('090-0000-0000','070-1010-1101'),('AB-1234567-89','KX-9081706-15'),('普通 1234567','普通 8010119'),('平成30年10月1日','平成21年1月11日'),('12-3456789','71-0110982'),('220-0012','150-0011'),('092-000-0000','011-211-0101'),('4-5-6','11-10-1'),('1-2-3','10-1-18'),('0120-000-000','0800-111-0101')]
def alt(t):
    for a, b in SWAP:
        t = t.replace(a, b)
    return t
F = '/System/Library/Fonts/'
FONTS = [F+'ヒラギノ角ゴシック W3.ttc', F+'ヒラギノ明朝 ProN.ttc']
W, H = 1654, 2339
# (x, y, 大きさ, 文字, 種類 or None)
def form(rows, title, extra):
    out = [(700, 120, 44, title, None)]
    y = 260
    for label, vals in rows:
        out.append((150, y, 26, label, None))
        for x, v, k in vals: out.append((x, y, 30, v, k))
        y += 85
    for i, t in enumerate(extra): out.append((150, y + 60 + 60*i, 26, t, None))
    return out
DOCS = {
 'moushikomi': form([('フリガナ', [(480,'ミホン タロウ','name')]), ('氏名', [(480,'見本 太郎','name')]), ('生年月日', [(480,'1985年4月1日','birthDate')]),
   ('郵便番号', [(480,'〒100-0001','postalCode')]), ('住所', [(480,'東京都千代田区見本町1丁目2番3号','address')]), ('', [(480,'見本マンション405号室','address')]),
   ('電話番号', [(480,'03-0000-0000','phone')]), ('携帯', [(480,'090-0000-0000','phone')]), ('メール', [(480,'taro@example.com','email')]),
   ('お客様番号', [(480,'AB-1234567-89','code')]), ('口座番号', [(480,'普通 1234567','code')]), ('申込日', [(480,'2026年12月1日','date')])],
   '利用申込書', ['ご利用金額 1,234,567円(税込)', '規約第12条に基づき、2026年度の申し込みを受け付けます。']),
 'ryoshusho': [(600,120,44,'電気料金領収証',None),(150,280,34,'見本 花子 様','name'),(150,400,26,'ご使用場所',None),(420,400,26,'横浜市中区見本町4-5-6','address'),
   (150,480,26,'供給地点特定番号',None),(520,480,26,'03-0000-1234-5678-9012-3456','code'),(150,560,26,'お客さま番号',None),(520,560,26,'12345-67890-1-23','code'),
   (150,640,26,'ご使用期間 11月5日〜12月4日',None),(150,740,30,'ご請求金額 8,765円',None),(150,2050,24,'お問い合わせ 0120-000-000','phone'),(150,2110,24,'見本電力株式会社 東京都港区見本1-1-1','address')],
 'keiyaku': [(650,120,44,'賃貸借契約書',None),(150,260,26,'第1条 貸主は、次の物件を借主に賃貸する。',None),(150,340,26,'所在地',None),(420,340,26,'大阪市北区見本3丁目4番5号','address'),
   (150,400,26,'賃料 月額 85,000円',None),(150,480,26,'第2条 契約期間は令和8年4月1日から2年間とする。','date'),(150,1700,26,'借主',None),(150,1760,26,'住所',None),(420,1760,26,'名古屋市中区見本2-7-1','address'),
   (150,1820,26,'氏名',None),(420,1820,26,'見本 次郎','name'),(150,1880,26,'連絡先',None),(420,1880,26,'080-0000-0000','phone')],
 'kojin': [(560,120,44,'生命保険料控除証明書',None),(150,260,26,'〒220-0012','postalCode'),(150,310,26,'神奈川県横浜市西区見本5-6-7','address'),(150,360,26,'見本ハイツ201','address'),(150,430,32,'見本 三郎 様','name'),
   (150,560,26,'証券番号',None),(480,560,28,'12-3456789','code'),(150,630,26,'契約者名',None),(480,630,28,'見本 三郎','name'),(150,700,26,'契約日',None),(480,700,28,'平成30年10月1日','date'),
   (150,770,26,'証明額 54,000円',None),(150,2100,24,'見本生命保険株式会社 TEL 03-0000-1111','phone')],
 'rirekisho': [(700,120,44,'履歴書',None),(1050,200,24,'2026年11月20日現在','date'),(150,300,24,'ふりがな',None),(400,300,24,'みほん はなこ','name'),(150,370,28,'氏名',None),(400,360,44,'見本 花子','name'),
   (150,470,26,'平成5年6月7日生(満33歳)','birthDate'),(150,560,26,'現住所',None),(400,560,26,'福岡県福岡市中央区見本1-2-3','address'),(150,640,26,'電話',None),(400,640,26,'092-000-0000','phone'),
   (150,720,26,'E-mail',None),(400,720,26,'hanako.m@example.co.jp','email'),(150,860,26,'平成24年 4月 見本大学 入学',None),(150,920,26,'平成28年 3月 見本大学 卒業',None),(150,980,26,'平成28年 4月 見本商事株式会社 入社',None)],
}
expected = {}; rnd = random.Random(1224)
for d, (name, rows) in enumerate(DOCS.items()):
    im = Image.new('RGB', (W, H), 'white'); dr = ImageDraw.Draw(im); boxes = []
    for x, y, size, text, kind in rows:
        if not text: continue
        if ALT: text = alt(text)
        f = ImageFont.truetype(FONTS[(d + ALT) % 2], size); dr.text((x, y), text, fill=(25, 25, 25), font=f)
        if kind: boxes.append((kind, text, dr.textbbox((x, y), text, font=f)))
    for cond in ('200dpi', '150dpi', 'photo'):
        out, deg = im, 0
        if cond == '150dpi': out = im.resize((W*3//4, H*3//4), Image.LANCZOS)
        if cond == 'photo':
            deg = -0.8 if ALT else 1.2; out = im.rotate(deg, Image.BICUBIC, fillcolor='white').filter(ImageFilter.GaussianBlur(1.1))
            shade = Image.linear_gradient('L').resize((W, H)).point(lambda v: 150 + v * 90 // 255)
            out = Image.composite(out, Image.new('RGB', (W, H), (95, 90, 80)), shade)
            noise = Image.effect_noise((W, H), 14).convert('RGB'); out = Image.blend(out, noise, 0.08)
        fields = []
        for kind, text, (x0, y0, x1, y1) in boxes:
            pts = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
            if deg:   # PIL の回転は反時計回り（画面の座標で中心まわり）
                a = math.radians(deg); cx, cy = W/2, H/2
                pts = [(cx+(x-cx)*math.cos(a)+(y-cy)*math.sin(a), cy-(x-cx)*math.sin(a)+(y-cy)*math.cos(a)) for x, y in pts]
            xs, ys = zip(*pts)
            fields.append({'kind': kind, 'text': text, 'poly': [[x/W, y/H] for x, y in pts], 'box': [min(xs)/W, min(ys)/H, (max(xs)-min(xs))/W, (max(ys)-min(ys))/H]})
        fn = f'{name}-{cond}.png'; out.save(os.path.join(OUT, fn)); expected[fn] = {'condition': cond, 'fields': fields}
json.dump(expected, open(os.path.join(OUT, 'fields-expected.json'), 'w'), ensure_ascii=False, indent=1)
print(len(expected), 'files', sum(len(v['fields']) for v in expected.values()), 'fields')
