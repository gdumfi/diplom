#!/usr/bin/env python3
"""Сводные таблицы сравнительного эксперимента.

Читает manifest.tsv и raw/*.tsv из каталога результатов, печатает Markdown и пишет
verdicts.tsv (вердикт каждого инструмента по каждому файлу).

Файл, который инструмент не смог обработать (ERR), считается не обнаруженным: для
уязвимого контракта это пропуск. Число таких файлов показано отдельным столбцом.
"""
import csv
import math
import os
import statistics
import sys

OUT = sys.argv[1]
SETS = [("pairs", "Парный корпус (истина проверена исполнением)"),
        ("holdout", "Отложенный набор (истина проверена исполнением)"),
        ("corpus08", "Корпус 0.8 (авторская разметка)"),
        ("smartbugs", "SmartBugs, reentrancy (сторонняя разметка, только уязвимые)")]
TOOLS = [("scsa", "анализатор"), ("pipe", "анализатор и KLEE"),
         ("slither", "Slither"), ("mythril", "Mythril")]


def rows(name):
    path = os.path.join(OUT, name)
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8") as f:
        return [r for r in csv.reader(f, delimiter="\t", quoting=csv.QUOTE_NONE) if r]


def wilson(k, n):
    """95 %-й доверительный интервал Уилсона для доли k/n."""
    if n == 0:
        return "н/д"
    z = 1.96
    p = k / n
    c = (p + z * z / (2 * n)) / (1 + z * z / n)
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return f"{max(0.0, c - h):.2f}–{min(1.0, c + h):.2f}"


manifest = rows("manifest.tsv")
verdict, secs, note = {}, {}, {}
for tool in ("scsa", "slither", "mythril"):
    for s, f, v, t, n in rows(f"raw/{tool}.tsv"):
        verdict[tool, f] = v
        secs.setdefault(tool, []).append(float(t))
        note[tool, f] = n
klee = rows("raw/klee.tsv")
confirmed = {(s, n) for s, n, fn, v, t in klee if v == "CONFIRMED"}
have = [t for t, _ in TOOLS if t in secs or (t == "pipe" and klee and "scsa" in secs)]
for s, f, truth, solc in manifest:
    if "pipe" in have:
        name = os.path.basename(f)[:-4]
        yes = verdict["scsa", f] == "YES" and (s, name) in confirmed
        verdict["pipe", f] = "YES" if yes else ("ERR" if verdict["scsa", f] == "ERR" else "NO")

print("# Сравнительный эксперимент: обнаружение reentrancy\n")
print(f"Файлов: {len(manifest)}. Вердикт «уязвим» у каждого инструмента определён в "
      "`tool_*.sh`. В скобках 95 %-й интервал Уилсона.\n")
for key, title in SETS:
    files = [(f, truth) for s, f, truth, _ in manifest if s == key]
    if not files:
        continue
    nv = sum(1 for _, t in files if t == "vuln")
    ns = len(files) - nv
    print(f"## {title}\n\nУязвимых: {nv}, безопасных: {ns}.\n")
    print("| Инструмент | Найдено уязвимых | Ложных на безопасных | Не обработано | Точность |")
    print("|---|---|---|---|---|")
    for tool, label in TOOLS:
        if tool not in have:
            continue
        tp = sum(1 for f, t in files if t == "vuln" and verdict[tool, f] == "YES")
        fp = sum(1 for f, t in files if t == "safe" and verdict[tool, f] == "YES")
        err = sum(1 for f, _ in files if verdict[tool, f] == "ERR")
        prec = f"{tp / (tp + fp):.3f}" if tp + fp else "н/д"
        fpcell = f"{fp} из {ns} ({wilson(fp, ns)})" if ns else "—"
        print(f"| {label} | {tp} из {nv} ({wilson(tp, nv)}) | {fpcell} | {err} | {prec} |")
    print()
    for tool, label in TOOLS:
        if tool not in have:
            continue
        bad = [os.path.basename(f)[:-4] + ("" if verdict[tool, f] != "ERR" else " (не обработан)")
               for f, t in files if (verdict[tool, f] == "YES") != (t == "vuln")]
        if bad:
            print(f"Ошибки, {label}: {', '.join(bad)}.\n")

print("## Время на один файл, секунды\n")
print("| Инструмент | Медиана | 90-й процентиль | Максимум | Всего |")
print("|---|---|---|---|---|")
times = [(label, secs[t]) for t, label in TOOLS if t in secs]
if klee:
    times.insert(1, ("KLEE, на одну функцию", [float(r[4]) for r in klee]))
for label, xs in times:
    xs = sorted(xs)
    p90 = xs[min(len(xs) - 1, math.ceil(0.9 * len(xs)) - 1)]
    print(f"| {label} | {statistics.median(xs):.2f} | {p90:.2f} | {xs[-1]:.2f} | {sum(xs):.0f} |")

print("\n## Необработанные файлы\n")
print("| Инструмент | Файл | Причина |")
print("|---|---|---|")
for tool, label in TOOLS:
    for s, f, truth, solc in manifest:
        if tool != "pipe" and verdict.get((tool, f)) == "ERR":
            print(f"| {label} | {os.path.basename(f)} | {note[tool, f]} |")
bad_klee = [r for r in klee if r[3] in ("ERR", "TIMEOUT")]
for s, n, fn, v, t in bad_klee:
    print(f"| KLEE | {n}.sol, функция {fn} | {v} |")

with open(os.path.join(OUT, "verdicts.tsv"), "w", encoding="utf-8") as f:
    f.write("набор\tфайл\tистина\t" + "\t".join(label for t, label in TOOLS if t in have) + "\n")
    for s, path, truth, solc in manifest:
        f.write(f"{s}\t{os.path.basename(path)}\t{truth}\t"
                + "\t".join(verdict[t, path] for t, _ in TOOLS if t in have) + "\n")
