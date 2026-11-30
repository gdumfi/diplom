#!/usr/bin/env bash
#
# manifest.sh — список файлов сравнительного эксперимента.
# Печатает строки: набор <TAB> путь от benchmarks/ <TAB> истина (vuln|safe) <TAB> версия solc.
#
# Наборы:
#   pairs     — klee_pairs, истина установлена исполнением в EVM (метка `// truth:`);
#   holdout   — отложенный набор: написан без знания устройства анализатора и после
#               окончания его настройки, истина также установлена исполнением;
#   corpus08  — corpus08, авторская разметка `// expect:`; берутся только файлы с меткой
#               reentrancy (уязвим) и none (безопасен), остальные классы вне сравнения;
#   smartbugs — сторонний набор SmartBugs (reentrancy), все файлы размечены как уязвимые.
#
# Наборы corpus и smartbugs/ported в сравнение не входят: они написаны на диалекте
# рукописного фронтенда и настоящим solc не компилируются (msg.value вне payable-функции),
# поэтому Slither и Mythril на них запустить нельзя.

set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.."

for f in klee_pairs/*.sol; do
    t="$(sed -n 's#^// truth: *##p' "$f" | head -1)"
    printf 'pairs\t%s\t%s\t0.8.19\n' "$f" "$t"
done

for f in holdout/*.sol; do
    t="$(sed -n 's#^// truth: *##p' "$f" | head -1)"
    printf 'holdout\t%s\t%s\t0.8.19\n' "$f" "$t"
done

for f in corpus08/*.sol; do
    e="$(grep -oE 'expect: *[a-z-]+' "$f" | head -1 | sed 's/expect: *//')"
    case "$e" in
        reentrancy) printf 'corpus08\t%s\tvuln\t0.8.19\n' "$f" ;;
        none)       printf 'corpus08\t%s\tsafe\t0.8.19\n' "$f" ;;
    esac
done

for f in smartbugs/clone_reentrancy/*.sol; do
    if grep -qE 'pragma solidity *\^?0\.5' "$f"; then v=0.5.17; else v=0.4.26; fi
    printf 'smartbugs\t%s\tvuln\t%s\n' "$f" "$v"
done
