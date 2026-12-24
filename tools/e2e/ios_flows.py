#!/usr/bin/env python3
"""把 tools/e2e 的 Maestro 流程轉成 iOS 版，寫到指定資料夾（給 ios.sh 用）。"""
import os
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
CONFIRM = {"void_confirm": "Void|作廢這筆", "goal_delete_confirm": "Delete|刪除", "import_replace": "Replace|取代",
           "import_password_ok": "Next|下一步"}


# Maestro often cannot see inside the system file screens, so these are tapped by position.
# A tap is lost while such a screen is still loading; repeat it until the app is back.
SCREEN_OPEN = "- extendedWaitUntil: { notVisible: { id: backup_import }, timeout: 30000 }\n- waitForAnimationToEnd\n"


def tap_until(visible: str, *points: str) -> str:
    text = f"- repeat:\n    times: 5\n    while: {{ notVisible: {visible} }}\n    commands:\n"
    for point in points:
        text += f"      - runFlow:\n          when: {{ notVisible: {visible} }}\n          commands:\n"
        text += f'            - tapOn: {{ point: "{point}" }}\n            - waitForAnimationToEnd\n'
    return text


def convert(text: str) -> str:
    text = text.replace("appId: com.ruru.cacao", "appId: com.zeyanlin.cacao")
    fake = f', fakeGoogle: "{os.environ["FAKE_GOOGLE"]}"' if "FAKE_GOOGLE" in os.environ else ""
    text = text.replace("clearState: true", f'clearState: true\n    arguments: {{ AppleLanguages: "(en)"{fake} }}')
    text = re.sub(r"id: (back|child_back|pin_back)$", "id: BackButton", text, flags=re.M)
    text = re.sub(r"^- hideKeyboard$", "- tapOn: { id: keyboard_done, optional: true }", text, flags=re.M)
    # Typing leaves the keyboard and the pinned save button over the next field.
    done = "- tapOn: { id: keyboard_done, optional: true }\n"
    text = re.sub(rf"^( *)(- inputText: .*\n)(?! *{re.escape(done)}| *# keyboard stays open)", rf"\1\2\1{done}", text, flags=re.M)
    # A long press opens the context menu first.
    text = re.sub(r"(- longPressOn:\n    id: .*\n)", r'\1- tapOn: { text: "Void|作廢這筆" }\n', text)
    save = SCREEN_OPEN + tap_until("{ id: backup_import }", "87%,11%")
    text = text.replace('- tapOn:\n    text: "(?i)save|儲存"\n', save)
    # On My iPhone, then the only file. The open screen may start on Recents, which is empty: then Browse.
    pick = SCREEN_OPEN + tap_until('{ text: "Replace|取代|Backup password|備份檔密碼" }', "50%,33%", "17%,26%", "69%,94%")
    text = text.replace('- tapOn:\n    text: "cacao-.*\\\\.cacao"\n', pick)
    # The password alert opens with its field focused.
    text = re.sub(r"^ *- tapOn:\n *text: Backup password\n *index: 1\n", "", text, flags=re.M)
    for tag, label in CONFIRM.items():
        text = re.sub(rf"id: {tag}$", f'text: "{label}"', text, flags=re.M)
    return text


out = Path(sys.argv[1])
for source in HERE.rglob("*.yaml"):
    target = out / source.relative_to(HERE)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(convert(source.read_text(encoding="utf-8")), encoding="utf-8")
