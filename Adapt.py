"""UI seams shared across releases. Never decide from a version number."""
import re

MAIN = "rust/crates/nekodrop-gpui/src/main.rs"
GENERAL = MAIN.replace("main.rs", "general.rs")
DESK = MAIN.replace("main.rs", "desk.rs")

# Bind the lightweight title bar to the upstream close action. This mapping
# changes only the native chrome being replaced; Alt+F4, tray messaging and
# the behavior of the underlying action stay in the original source.
OLD = '''                |s, w, cx| s.close_panel(w, cx),
            ).aria_label(L::t("send.close"))));'''
NEW = '''                Ui::explicit_close,
            ).aria_label(L::t(if self.quits_on_close() { "tray.quit" } else { "send.close" }))));'''
MAC_OLD = '                        if i==0||s.page==Main{s.close_panel(w,cx)}'
MAC_NEW = '''                        if i==0{s.explicit_close(w,cx)}
                        else if s.page==Main{s.close_panel(w,cx)}'''

def once(text, old, new, context):
    if text.count(old) != 1:
        raise ValueError("Review changed UI hook in " + context)
    return text.replace(old, new, 1)

def bind_chrome(text):
    if 'Ui::explicit_close,' not in text:
        return text, False
    text = once(text, NEW, OLD, MAIN)
    return once(text, MAC_NEW, MAC_OLD, MAIN), True

def attach_close(text):
    return once(text, '112002,cx,|s,w,cx|s.close_panel(w,cx)).aria_label(L::t("send.close"))',
                '112002,cx,Ui::explicit_close).aria_label(L::t(if self.quits_on_close() { "tray.quit" } else { "send.close" }))', DESK)

# New boolean rows can appear alongside the startup/hotkey controls whose
# layout we replace. Capture ONLY the complete upstream toggle pattern.
# Preserve original text, callback, ID and order. Recover the actual persisted
# setting key from the patch implementation instead of guessing its casing.
TOGGLE = re.compile(r'''        let (?P<var>\w+) = g\.(?P<field>\w+)\.unwrap_or\(self\.state\.\w+\);
        let label = L::t\("set\.\w+"\);
        let y = group\.row\(cx, label\.clone\(\), L::t\("set\.\w+"\), 40\., false\);
        group\.child\(accessibility::toggle\(click\(
            pages::toggle\(482\., y - 10\., (?P=var), self\.still\),
            \d+,
            cx,
            move \|s, _, _\| s\.prefs\.general\.(?P=field) = Some\(!(?P=var)\),
        \), label, (?P=var)\)\);
''')

START = '        ), L::t("set.startup"), startup));\n'
END = '        let y = group.row(cx, L::t("set.hotkey"), hint, 40., false);'

def take_rows(text):
    if text.count(START) != 1 or text.count(END) != 1:
        return text, ''
    left, tail = text.split(START)
    rows, sep, rest = tail.partition(END)
    if not sep or not rows or TOGGLE.sub('', rows):
        return text, ''
    def adapt(match):
        field = match['field']
        keys = re.findall(r'if let Some\(v\) = self\.' + re.escape(field) +
                          r'\.filter\([^\n]+\) \{\s*p\["(\w+)"\] = json!\(v\);', text)
        if len(keys) != 1:
            raise ValueError("Review setting binding in " + GENERAL + ": " + field)
        icon = 'close' if field == 'quit_on_home_close' else 'sliders'
        return (match[0].replace('group.row(', 'group.row_icon(')
                .replace('40., false);', f'44., false, "{icon}");\n        self.draft_row("{keys[0]}", *top + y);')
                .replace('pages::toggle(482.,', 'pages::toggle(forms::RIGHT - 38.,'))
    return left + START + sep + rest, TOGGLE.sub(adapt, rows)

def put_rows(text, rows):
    return once(text, START, START + rows, GENERAL)

def modify(root, path, text, git):
    file = root / path
    data = text.encode('utf-8')
    if file.read_bytes() != data:
        file.write_bytes(data)
        git('add', '--', path)

def reference(main):
    # Only defines a merge ancestor. The output is always based on the new
    # author checkout, including all files outside the UI allowlist.
    if 'gpui_platform::application(' not in main:
        return '1568720919816cc937c892ef412ea119bde37ee6'
    if 'Ui::explicit_close,' in main:
        return '7241036f0b6722e22d64293ec78034ed057125b3'
    return 'e26f445496efa273ca3ef8d54dfc0de4ab4003fb'

def validate(root):
    # Detect an apparently clean merge that disconnected an author setting.
    import subprocess
    def original(path):
        return subprocess.check_output(['git','-C',str(root),'show','HEAD:'+path]).decode('utf-8')
    def check(value, path):
        if not value:
            raise ValueError('Review upstream UI binding in '+path)
    main = (root/MAIN).read_text('utf-8')
    if 'Ui::explicit_close,' in original(MAIN):
        check('Ui::explicit_close' in (root/DESK).read_text('utf-8')
              and 'request_home_quit()' in main and 'shell::start(&mut ui,' in main, MAIN)
    general = (root/GENERAL).read_text('utf-8')
    for match in TOGGLE.finditer(original(GENERAL)):
        field = match['field']
        check('s.prefs.general.'+field+' = Some(!'+match['var']+')' in general, GENERAL)
    if 'self.quit_on_home_close' in original(GENERAL):
        check('self.draft_row("QuitOnHomeClose"' in general and 'set.quitOnHomeCloseHint' in general, GENERAL)
