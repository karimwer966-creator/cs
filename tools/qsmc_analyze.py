#!/usr/bin/env python3
"""
qsmc_analyze.py — محلّل نتائج QuantumSMC v13.37 (بدون أي مكتبات خارجية)

الاستخدام:
    python qsmc_analyze.py QuantumSMC_Trades_XAUUSD_PeriodM15.csv
    python qsmc_analyze.py trades.csv --walkforward

الملف الذي يقرأه هو نفسه الذي يكتبه المؤشر/الـ EA في:
    <Terminal Data Folder>/Common/Files/QuantumSMC_Trades_<SYMBOL>_<TF>.csv
(مثال ويندوز: C:\\Users\\<user>\\AppData\\Roaming\\MetaQuotes\\Terminal\\Common\\Files)

ماذا يُخرج؟ إحصاءات R الحقيقية (بعد العمولة والانزلاق) + تفصيل حسب
الجلسة/حالة السوق/التقييم + اختبار ثبات (نصف أول مقابل نصف ثانٍ).

لا يحسب أي شيء من بيانات السوق — فقط من الصفقات المسجّلة.
"""
import argparse
import csv
import math
import os
import sys
from collections import defaultdict

MANDATORY = ("outcome", "net_r")


def load(path):
    if not os.path.exists(path):
        sys.exit(f"[x] لا يوجد ملف: {path}")
    rows = []
    with open(path, newline="", encoding="utf-8-sig", errors="replace") as fh:
        rd = csv.DictReader(fh)
        if not rd.fieldnames:
            sys.exit("[x] الملف فارغ أو ليس CSV.")
        missing = [c for c in MANDATORY if c not in rd.fieldnames]
        if missing:
            sys.exit(f"[x] أعمدة ناقصة: {missing}\n    الموجود: {rd.fieldnames}")
        for raw in rd:
            try:
                rows.append({
                    "net_r": float(raw["net_r"]),
                    "gross_r": float(raw.get("gross_r") or 0.0),
                    "outcome": (raw.get("outcome") or "").strip(),
                    "side": (raw.get("side") or "").strip().upper(),
                    "session": (raw.get("session") or "N/A").strip() or "N/A",
                    "regime": (raw.get("regime") or "N/A").strip() or "N/A",
                    "grade": (raw.get("grade") or "N/A").strip() or "N/A",
                    "score": int(float(raw.get("score") or 0)),
                    "time": (raw.get("closed_time") or "").strip(),
                })
            except (TypeError, ValueError):
                continue
    if not rows:
        sys.exit("[x] لا صفقات صالحة في الملف.")
    return rows


def stats(rows):
    n = len(rows)
    rs = [r["net_r"] for r in rows]
    wins = [x for x in rs if x > 0]
    losses = [x for x in rs if x <= 0]
    gross_win = sum(wins)
    gross_loss = -sum(losses)
    equity, peak, dd, dd_max = 0.0, 0.0, 0.0, 0.0
    streak, streak_max = 0, 0
    for x in rs:
        equity += x
        peak = max(peak, equity)
        dd = peak - equity
        dd_max = max(dd_max, dd)
        streak = streak + 1 if x <= 0 else 0
        streak_max = max(streak_max, streak)
    return {
        "n": n,
        "win_rate": 100.0 * len(wins) / n,
        "net_r": sum(rs),
        "expectancy": sum(rs) / n,
        "gross_win": gross_win,
        "gross_loss": gross_loss,
        "profit_factor": (gross_win / gross_loss) if gross_loss > 0 else float("inf"),
        "avg_win": (gross_win / len(wins)) if wins else 0.0,
        "avg_loss": (-gross_loss / len(losses)) if losses else 0.0,
        "max_dd_r": dd_max,
        "max_loss_streak": streak_max,
        "best": max(rs),
        "worst": min(rs),
    }


def show(title, s):
    print(f"\n=== {title} ===")
    print(f"  عدد الصفقات        : {s['n']}")
    print(f"  نسبة الربح         : {s['win_rate']:.1f}%")
    print(f"  صافي R             : {s['net_r']:+.2f}")
    print(f"  التوقّع (R/صفقة)   : {s['expectancy']:+.3f}")
    print(f"  معامل الربح        : {s['profit_factor']:.2f}")
    print(f"  متوسط ربح/خسارة    : {s['avg_win']:+.2f} / {s['avg_loss']:+.2f}")
    print(f"  أقصى تراجع (R)     : {s['max_dd_r']:.2f}")
    print(f"  أطول سلسلة خسائر   : {s['max_loss_streak']}")
    print(f"  أفضل/أسوأ صفقة     : {s['best']:+.2f} / {s['worst']:+.2f}")


def breakdown(rows, key):
    groups = defaultdict(list)
    for r in rows:
        groups[r[key]].append(r)
    print(f"\n--- التفصيل حسب {key} ---")
    print(f"  {'قيمة':<18}{'N':>5}{'WinRate':>10}{'NetR':>9}{'ExpR':>9}")
    for name in sorted(groups, key=lambda k: -len(groups[k])):
        s = stats(groups[name])
        print(f"  {name[:17]:<18}{s['n']:>5}{s['win_rate']:>9.1f}%{s['net_r']:>+9.2f}{s['expectancy']:>+9.3f}")


def verdict(s):
    print("\n=== الحكم ===")
    problems = []
    if s["n"] < 100:
        problems.append(f"حجم العينة صغير ({s['n']} < 100) — النتائج غير ذات دلالة إحصائية.")
    if s["net_r"] <= 0:
        problems.append("صافي R سالب — النظام لا يربح بعد التكاليف.")
    if s["profit_factor"] < 1.3:
        problems.append(f"معامل ربح ضعيف ({s['profit_factor']:.2f} < 1.30).")
    if s["max_dd_r"] > 15:
        problems.append(f"تراجع كبير ({s['max_dd_r']:.1f}R) — راجع المخاطرة لكل صفقة.")
    if s["expectancy"] < 0.05:
        problems.append(f"توقّع هامشي ({s['expectancy']:+.3f}R) — لا يحتمل تدهور السوق.")
    if problems:
        for p in problems:
            print(f"  [!] {p}")
        print("  => لا تُشغّل هذا على حساب حقيقي بهذه الأرقام.")
    else:
        print("  [+] الأرقام مقبولة مبدئيًا — لكن اختبر عيّنة أخرى (Walk-Forward) قبل الحقيقي.")


def main():
    ap = argparse.ArgumentParser(description="محلّل صفقات QuantumSMC")
    ap.add_argument("csv", help="مسار ملف QuantumSMC_Trades_*.csv")
    ap.add_argument("--walkforward", action="store_true",
                    help="قارن النصف الأول بالنصف الثاني (ثبات خارج العينة)")
    ap.add_argument("--no-breakdown", action="store_true")
    args = ap.parse_args()

    rows = load(args.csv)
    rows.sort(key=lambda r: r["time"])
    show("الإجمالي", stats(rows))

    if args.walkforward and len(rows) >= 40:
        mid = len(rows) // 2
        a, b = stats(rows[:mid]), stats(rows[mid:])
        show("النصف الأول (In-Sample)", a)
        show("النصف الثاني (Out-of-Sample)", b)
        print("\n=== الثبات ===")
        if a["expectancy"] > 0 and b["expectancy"] > 0:
            print(f"  [+] التوقّع موجب في النصفين ({a['expectancy']:+.3f} / {b['expectancy']:+.3f})")
        else:
            print(f"  [!] التوقّع ليس موجبًا في النصفين ({a['expectancy']:+.3f} / {b['expectancy']:+.3f})")
            print("      => على الأرجح تحسين على الماضي (Overfit) وليس ميزة حقيقية.")
    elif args.walkforward:
        print("\n[!] أقل من 40 صفقة — لا معنى لتقسيم العينة.")

    if not args.no_breakdown:
        for key in ("session", "regime", "grade", "side"):
            if any(r[key] not in ("", "N/A") for r in rows):
                breakdown(rows, key)

    verdict(stats(rows))
    print("\nملاحظة: كل الأرقام بالـ R (وحدة المخاطرة) وليست نقودًا.")


if __name__ == "__main__":
    main()
