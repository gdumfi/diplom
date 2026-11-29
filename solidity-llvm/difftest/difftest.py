#!/usr/bin/env python3
"""Дифференциальный тест трансляции: наш IR против настоящей EVM.

Один и тот же контракт исполняется двумя способами на одинаковых входах:
  1) эталонный solc -> байт-код -> EVM (Foundry);
  2) наш компилятор -> LLVM IR -> обычная программа (--emit-exec + runtime.c).
Сравниваются: был ли откат, возвращённое значение, значения переменных состояния
после вызова. Любое расхождение — это либо ошибка трансляции, либо осознанное
отступление от семантики языка; и то и другое должно быть известно и записано.

Пример:
    python3 difftest.py corpus/counter.sol --cases 200 --seed 1
"""

import argparse
import json
import os
import shutil
import sys
import tempfile

import cases as casegen
import evm_side
import ir_side

# коды Panic(uint256) из документации Solidity — чтобы расхождение было названо
PANIC = {0x01: "assert", 0x11: "арифметическое переполнение", 0x12: "деление на ноль"}
PANIC_SELECTOR = "0x4e487b71"


def revert_reason(data):
    """Человекочитаемая причина отката EVM по возвращённым данным."""
    if data in ("", "0x"):
        return "откат без данных (require)"
    if data.startswith(PANIC_SELECTOR):
        code = int(data[len(PANIC_SELECTOR):], 16)
        return f"Panic({code:#04x}): {PANIC.get(code, 'другая причина')}"
    return "откат с данными"


def classify(evm, ir):
    """None, если результаты совпали; иначе короткое название вида расхождения."""
    if evm["ok"] != ir["ok"]:
        if not evm["ok"]:
            return f"EVM откатила, IR выполнился — {revert_reason(evm['revert'])}"
        return "IR откатил, EVM выполнилась"
    if not evm["ok"]:
        return None                       # оба откатили: состояние не меняется
    if evm["ret"] != ir["ret"]:
        return "разное возвращённое значение"
    if evm["state"] != ir["state"]:
        return "разное состояние после вызова"
    return None


def layout_differences(contract, evm):
    """Статическая сверка: наши номера ячеек против раскладки solc."""
    diffs = []
    for v in contract["state"]:
        theirs = evm["variables"].get(v["name"])
        if theirs is None:
            diffs.append(f"{v['name']}: нет в раскладке solc")
        elif theirs["slot"] != v["slot"] or theirs["offset"] != 0:
            diffs.append(f"{v['name']}: у нас ячейка {v['slot']}, у solc ячейка "
                         f"{theirs['slot']} со смещением {theirs['offset']} байт")
    return diffs


def run_contract(sol_path, per_function, seed, keep):
    workdir = tempfile.mkdtemp(prefix="difftest-")
    try:
        sol_name = os.path.basename(sol_path)
        shutil.copy(sol_path, os.path.join(workdir, sol_name))

        contract = ir_side.describe(workdir, sol_name)
        index, nslots = ir_side.build(workdir, sol_name)
        evm = evm_side.prepare(workdir, sol_name, contract["name"])

        all_cases = casegen.generate(contract, per_function, seed)
        ir_results = ir_side.run(workdir, contract, index, nslots, all_cases)
        evm_results = evm_side.run(evm, contract, all_cases)

        report = {"contract": contract["name"], "source": sol_name, "seed": seed,
                  "cases": len(all_cases), "layout": layout_differences(contract, evm),
                  "functions": {}, "divergences": {}}
        for case, e, i in zip(all_cases, evm_results, ir_results):
            fn = report["functions"].setdefault(
                case.fn, {"cases": 0, "agree": 0, "both_ok": 0, "both_revert": 0})
            fn["cases"] += 1
            kind = classify(e, i)
            if kind is None:
                fn["agree"] += 1
                fn["both_ok" if e["ok"] else "both_revert"] += 1
                continue
            d = report["divergences"].setdefault(kind, {"count": 0, "functions": [], "example": None})
            d["count"] += 1
            if case.fn not in d["functions"]:
                d["functions"].append(case.fn)
            if d["example"] is None:
                d["example"] = {"fn": case.fn, "sender": hex(case.sender),
                                "state": {k: hex(v) for k, v in case.state.items()},
                                "args": [hex(a) for a in case.args],
                                "evm": _show(e), "ir": _show(i)}
        return report
    finally:
        if keep:
            print(f"рабочий каталог сохранён: {workdir}", file=sys.stderr)
        else:
            shutil.rmtree(workdir, ignore_errors=True)


def _show(result):
    if not result["ok"]:
        return "откат"
    ret = "-" if result["ret"] is None else hex(result["ret"])
    return {"ret": ret, "state": {k: hex(v) for k, v in result["state"].items()}}


def print_report(report):
    total = report["cases"]
    agree = sum(f["agree"] for f in report["functions"].values())
    print(f"\n{report['contract']} ({report['source']}): совпало {agree} из {total}")
    for name, f in report["functions"].items():
        print(f"  {name}: {f['agree']}/{f['cases']} "
              f"(оба выполнились {f['both_ok']}, оба откатили {f['both_revert']})")
    for kind, d in report["divergences"].items():
        print(f"  РАСХОЖДЕНИЕ [{d['count']}] {kind} — функции: {', '.join(d['functions'])}")
    for line in report["layout"]:
        print(f"  РАСКЛАДКА {line}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("contracts", nargs="+", help="файлы .sol из поддерживаемого подмножества")
    ap.add_argument("--cases", type=int, default=200, help="случаев на каждую функцию")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--json", help="куда записать полный отчёт")
    ap.add_argument("--keep", action="store_true", help="не удалять рабочий каталог")
    a = ap.parse_args()

    reports = []
    for path in a.contracts:
        report = run_contract(path, a.cases, a.seed, a.keep)
        print_report(report)
        reports.append(report)
    if a.json:
        with open(a.json, "w") as f:
            json.dump(reports, f, ensure_ascii=False, indent=2)
    diverged = sum(d["count"] for r in reports for d in r["divergences"].values())
    total = sum(r["cases"] for r in reports)
    print(f"\nИтого: {total} случаев, расхождений {diverged}")
    return 1 if diverged else 0


if __name__ == "__main__":
    sys.exit(main())
