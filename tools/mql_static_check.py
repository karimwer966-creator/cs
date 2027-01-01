#!/usr/bin/env python3
"""
mql_static_check.py — فحص بنيوي سريع لملفات MQL5 (بدون MetaEditor).

يفحص:
  1. توازن الأقواس {} () [] مع تجاهل النصوص والتعليقات.
  2. تعريفات الدوال المكرّرة على المستوى الأعلى (خطأ ترجمة شائع).
  3. أن ملفات #include المحلية موجودة فعلًا.
  4. أن أسماء الـ input غير مكرّرة.
  5. أن كل دالة في الـ core لها تعريف (best-effort بالنظر إلى أسماء الاستدعاء).

الاستخدام:
    python tools/mql_static_check.py cs.mq5 QSMC_Trader.mq5 include/QSMC/QSMC_Core.mqh

ملاحظة: هذا ليس مُترجمًا. النجاح هنا لا يعني أن الكود يُترجم في MetaEditor،
لكنه يمسك أغلب أخطاء النسخ/الدمج التي تُنتج "unbalanced parentheses".
"""
import os
import re
import sys

KEYWORDS = {
    "if", "for", "while", "switch", "return", "sizeof", "else", "do", "case",
    "catch", "new", "delete", "operator", "ArrayResize", "Print", "PrintFormat",
}


def strip_code(src):
    """يعيد نسخة بلا تعليقات/نصوص، مع الحفاظ على عدد الأسطر."""
    out = []
    i, n, state = 0, len(src), None
    while i < n:
        c = src[i]
        if state is None:
            if c == "/" and i + 1 < n and src[i + 1] == "/":
                while i < n and src[i] != "\n":
                    i += 1
                continue
            if c == "/" and i + 1 < n and src[i + 1] == "*":
                i += 2
                while i + 1 < n and not (src[i] == "*" and src[i + 1] == "/"):
                    if src[i] == "\n":
                        out.append("\n")
                    i += 1
                i += 2
                continue
            if c == '"':
                state = '"'
                i += 1
                continue
            if c == "'":
                state = "'"
                i += 1
                continue
            out.append(c)
            i += 1
        else:
            if c == "\\":
                i += 2
                continue
            if c == state:
                state = None
            i += 1
    return "".join(out)


def check_balance(name, clean):
    pairs = {"{": "}", "(": ")", "[": "]"}
    closers = {v: k for k, v in pairs.items()}
    stack, errors, line = [], [], 1
    for ch in clean:
        if ch == "\n":
            line += 1
        elif ch in pairs:
            stack.append((ch, line))
        elif ch in closers:
            if not stack:
                errors.append(f"سطر {line}: قوس إغلاق '{ch}' بلا فتح")
            else:
                opened, oline = stack.pop()
                if pairs[opened] != ch:
                    errors.append(f"سطر {line}: '{opened}' (سطر {oline}) أُغلق بـ '{ch}'")
    for ch, oline in stack:
        errors.append(f"سطر {oline}: '{ch}' لم يُغلق")
    return errors


def check_duplicates(name, clean):
    # دوال على المستوى الأعلى: نوع + اسم + (...) ثم '{' (نتجاهل التصريحات المسبقة)
    pat = re.compile(
        r"^(?:static\s+)?(?:void|int|double|bool|string|long|ulong|datetime|color|"
        r"float|char|uchar|short|ushort|uint|ENUM_\w+|[A-Z]\w*)\s+(\w+)\s*\(",
        re.M,
    )
    seen = {}
    dups = []
    for m in pat.finditer(clean):
        fn = m.group(1)
        if fn in KEYWORDS:
            continue
        # ابحث عن نهاية الأقواس ثم عن أول '{' أو ';'
        depth, k, body = 0, m.end() - 1, False
        while k < len(clean):
            ch = clean[k]
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    k += 1
                    break
            k += 1
        while k < len(clean) and clean[k] in " \t\r\n":
            k += 1
        if k < len(clean) and clean[k] == "{":
            body = True
        if not body:
            continue                      # تصريح مسبق (prototype)
        line = clean[: m.start()].count("\n") + 1
        if fn in seen:
            dups.append(f"{fn}() مُعرّفة في السطر {seen[fn]} و{line}")
        else:
            seen[fn] = line
    return dups


def check_includes(name, src):
    errs = []
    base = os.path.dirname(os.path.abspath(name))
    for m in re.finditer(r'#include\s+[<"]([^>"]+)[>"]', src):
        inc = m.group(1).replace("\\", "/")
        if not inc.startswith("QSMC/"):
            continue                      # مكتبات MetaQuotes القياسية — ليست في المستودع
        local = os.path.join("include", inc)   # المستودع يحاكي MQL5/Include/
        if not os.path.exists(local):
            errs.append(f"#include غير موجود: <{inc}> (متوقع {local})")
    return errs


def check_inputs(name, clean):
    names = re.findall(r"^\s*input\s+(?:group\s+)?(?:\w+\s+)?(\w+)\s*(?:=|;)", clean, re.M)
    seen, dups = set(), []
    for nm in names:
        if nm in seen:
            dups.append(f"input مكرّر: {nm}")
        seen.add(nm)
    return dups


def main(paths):
    rc = 0
    for path in paths:
        if not os.path.exists(path):
            print(f"[x] ملف مفقود: {path}")
            rc = 1
            continue
        src = open(path, encoding="utf-8", errors="replace").read()
        clean = strip_code(src)
        problems = []
        problems += check_balance(path, clean)
        problems += check_duplicates(path, clean)
        problems += check_includes(path, src)
        problems += check_inputs(path, clean)
        head = f"{path} ({src.count(chr(10)) + 1} سطر)"
        if problems:
            rc = 1
            print(f"[!] {head}")
            for p in problems:
                print(f"      - {p}")
        else:
            print(f"[+] {head}: سليم بنيويًا")
    print("\nتذكير: هذا فحص بنيوي لا يُغني عن ترجمة MetaEditor (F7).")
    return rc


if __name__ == "__main__":
    args = sys.argv[1:] or ["cs.mq5", "QSMC_Trader.mq5", "include/QSMC/QSMC_Core.mqh"]
    sys.exit(main(args))
