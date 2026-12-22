"""note 用の貼り付けファイルを作る: python3 build_note.py <記事.md> <出力フォルダ>
1 行目「タイトル: 」2 行目「ハッシュタグ: 」、本文は ## / ### 見出し・「・」で始まる行は箇条書き・**太字**・URL だけの行はリンク。
出力: 01-タイトル.txt 02-ハッシュタグ.txt 03-本文.txt 03-本文.html 03-本文.applescript（HTML でクリップボードへ）cp.sh"""
import html, os, re, sys
src, out = sys.argv[1], sys.argv[2]
lines = open(src, encoding='utf-8').read().splitlines()
title = lines[0].split(':', 1)[1].strip(); tags = lines[1].split(':', 1)[1].strip()
body = '\n'.join(lines[2:]).strip('\n')
def inline(s):
    s = html.escape(s, quote=False)
    s = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', s)
    return s
parts, buf, ul = [], [], []
def flush():
    if buf: parts.append('<p>' + '<br>'.join(inline(x) for x in buf) + '</p>'); buf.clear()
    if ul: parts.append('<ul>' + ''.join('<li>' + inline(x) + '</li>' for x in ul) + '</ul>'); ul.clear()
for ln in body.splitlines():
    if not ln.strip(): flush(); continue
    if ln.startswith('### '): flush(); parts.append('<h3>' + inline(ln[4:]) + '</h3>'); continue
    if ln.startswith('## '): flush(); parts.append('<h2>' + inline(ln[3:]) + '</h2>'); continue
    if re.fullmatch(r'https?://\S+', ln.strip()):
        flush(); u = html.escape(ln.strip()); parts.append(f'<p><a href="{u}">{u}</a></p>'); continue
    if ln.startswith('・'):
        if buf: flush()
        ul.append(ln[1:]); continue
    if ul: flush()
    buf.append(ln)
flush()
h = '\n'.join(parts)
plain = re.sub(r'\*\*(.+?)\*\*', r'\1', body)
os.makedirs(out, exist_ok=True)
w = lambda n, s: open(os.path.join(out, n), 'w', encoding='utf-8').write(s)
w('01-タイトル.txt', title); w('02-ハッシュタグ.txt', tags); w('03-本文.txt', plain); w('03-本文.html', h)
esc = plain.replace('\\', '\\\\').replace('"', '\\"')
w('03-本文.applescript', 'set the clipboard to {«class HTML»:«data HTML' + h.encode('utf-8').hex().upper() + '», string:"' + esc + '"}\n')
w('cp.sh', '''#!/bin/sh
# ./cp.sh 1 … タイトル / 2 … ハッシュタグ / 3 … 本文（見出し・太字・箇条書き付きの HTML でクリップボードへ）
cd "$(dirname "$0")" || exit 1
case "$1" in
  3) osascript 03-本文.applescript && echo "copied: 本文（HTML）" ;;
  *) f=$(ls | grep "^0*$1-" | grep -v applescript | grep -v html | head -1); printf '%s' "$(cat "$f")" | pbcopy && echo "copied: $f" ;;
esac
''')
os.chmod(os.path.join(out, 'cp.sh'), 0o755)
print(title); print(len(plain), 'chars')
