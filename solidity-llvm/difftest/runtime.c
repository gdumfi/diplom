// рантайм для исполнения модуля, полученного через --emit-exec.
//
// читает со стандартного ввода по одному случаю на строку:
//   <номер функции> <sender> <value> <ячейка 0> ... <ячейка K-1> <арг 0> ... <арг N-1>
// все значения, кроме номера функции, — 256-битные числа в шестнадцатеричном виде.
// на каждую строку печатает результат:
//   OK <результат или -> <ячейка 0> ... <ячейка K-1>
//   REVERT
// при откате состояние не печатается: в EVM оно возвращается к исходному.
//
// запуск с аргументом --list печатает таблицу функций: "<номер> <имя> <арность> <есть результат>".

#include <setjmp.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define WORD 32        // байт в 256-битном слове
#define MAX_ARGS 16

// символы из модуля --emit-exec. 256-битное целое лежит в памяти как 32 байта,
// младший байт первым (x86-64); работаем с ним как с массивом байт
extern unsigned char scsa_exec_storage[];
extern unsigned char scsa_exec_sender[WORD];
extern unsigned char scsa_exec_value[WORD];
extern const int scsa_exec_nslots;
extern const int scsa_exec_nfuncs;
extern const char* const scsa_exec_names[];
extern const int scsa_exec_nargs[];
extern const int scsa_exec_hasret[];
void scsa_exec_dispatch(int idx);

static jmp_buf revert_jmp;
static unsigned char args[MAX_ARGS][WORD];
static unsigned char result[WORD];
static int has_result;

// --- функции, которые зовёт модуль ---

void scsa_rt_revert(void) { longjmp(revert_jmp, 1); }

void scsa_rt_arg(int idx, unsigned char* out) {
    if (idx < 0 || idx >= MAX_ARGS) { fprintf(stderr, "bad arg index %d\n", idx); exit(2); }
    memcpy(out, args[idx], WORD);
}

void scsa_rt_result(const unsigned char* in) {
    memcpy(result, in, WORD);
    has_result = 1;
}

// --- разбор и печать 256-битных чисел ---

static int hexval(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

// "0x1f" или "1f" -> 32 байта, младший первым. возвращает 0 при ошибке
static int parse_word(const char* s, unsigned char* out) {
    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) s += 2;
    size_t n = strlen(s);
    if (n == 0 || n > 2 * WORD) return 0;
    memset(out, 0, WORD);
    for (size_t i = 0; i < n; ++i) {
        int v = hexval(s[n - 1 - i]);          // i-я цифра с конца
        if (v < 0) return 0;
        out[i / 2] |= (unsigned char)(v << (4 * (i % 2)));
    }
    return 1;
}

static void print_word(const unsigned char* w) {
    fputs("0x", stdout);
    for (int i = WORD - 1; i >= 0; --i) printf("%02x", w[i]);
}

// --- один случай ---

static void run_case(char* line, long lineno) {
    char* save = NULL;
    char* tok = strtok_r(line, " \t\r\n", &save);
    if (!tok) return;                                   // пустая строка
    int fn = atoi(tok);
    if (fn < 0 || fn >= scsa_exec_nfuncs) {
        fprintf(stderr, "line %ld: bad function index %d\n", lineno, fn);
        exit(2);
    }
    const int nargs = scsa_exec_nargs[fn];
    if (nargs > MAX_ARGS) { fprintf(stderr, "too many args\n"); exit(2); }

    // порядок слов в строке: sender, value, ячейки, аргументы
    const int nwords = 2 + scsa_exec_nslots + nargs;
    for (int i = 0; i < nwords; ++i) {
        tok = strtok_r(NULL, " \t\r\n", &save);
        unsigned char* dst;
        if (i == 0) dst = scsa_exec_sender;
        else if (i == 1) dst = scsa_exec_value;
        else if (i < 2 + scsa_exec_nslots) dst = scsa_exec_storage + (size_t)(i - 2) * WORD;
        else dst = args[i - 2 - scsa_exec_nslots];
        if (!tok || !parse_word(tok, dst)) {
            fprintf(stderr, "line %ld: expected %d hex words\n", lineno, nwords);
            exit(2);
        }
    }

    has_result = 0;
    if (setjmp(revert_jmp)) {
        puts("REVERT");
        return;
    }
    scsa_exec_dispatch(fn);

    fputs("OK ", stdout);
    if (has_result) print_word(result); else putchar('-');
    for (int i = 0; i < scsa_exec_nslots; ++i) {
        putchar(' ');
        print_word(scsa_exec_storage + (size_t)i * WORD);
    }
    putchar('\n');
}

int main(int argc, char** argv) {
    if (argc > 1 && strcmp(argv[1], "--list") == 0) {
        for (int i = 0; i < scsa_exec_nfuncs; ++i)
            printf("%d %s %d %d\n", i, scsa_exec_names[i], scsa_exec_nargs[i], scsa_exec_hasret[i]);
        printf("slots %d\n", scsa_exec_nslots);
        return 0;
    }
    char* line = NULL;
    size_t cap = 0;
    long lineno = 0;
    while (getline(&line, &cap, stdin) != -1) run_case(line, ++lineno);
    free(line);
    return 0;
}
