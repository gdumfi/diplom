"""Генерация входов для дифференциального теста.

Случай — это полное описание одного вызова: кто вызывает, что лежит в переменных
состояния до вызова и какие аргументы переданы. Значения выбираются не равномерно:
равномерно случайные 256-битные числа почти никогда не равны друг другу и не лежат
у границ, а именно там компиляторы ошибаются. Поэтому на каждый случай собирается
небольшой «пул» значений, из которого берутся и переменные, и аргументы, — так
условия вида `a == b` и `msg.sender == owner` выполняются достаточно часто.
"""

import random
from dataclasses import dataclass, field

U256_MAX = (1 << 256) - 1
ADDR_MAX = (1 << 160) - 1

# граничные значения uint256: ноль, единица, окрестности переполнения, степени двойки
BOUNDARY = [0, 1, 2, 3, 7, 10, 255, 256,
            (1 << 128) - 1, 1 << 128, (1 << 128) + 1,
            1 << 255, (1 << 255) - 1,
            U256_MAX, U256_MAX - 1, U256_MAX - 2]


@dataclass
class Case:
    fn: str                      # имя вызываемой функции
    sender: int                  # адрес отправителя (160 бит)
    state: dict                  # имя переменной состояния -> значение до вызова
    args: list = field(default_factory=list)


def _uint(rng, pool):
    r = rng.random()
    if r < 0.08:
        return 0                      # ноль отдельно: делители, пустые балансы
    if r < 0.45:
        return rng.choice(pool)
    if r < 0.80:
        return rng.choice(BOUNDARY)
    if r < 0.90:
        return rng.randrange(0, 100)
    return rng.getrandbits(256)


def _value(rng, type_name, pool, addr_pool):
    if type_name == "uint256":
        return _uint(rng, pool)
    if type_name == "bool":
        return rng.randrange(2)
    if type_name == "address":
        return rng.choice(addr_pool)
    raise ValueError(f"тип {type_name} не поддерживается генератором")


def generate(contract, per_function, seed):
    """contract — описание из ir_side.describe(); возвращает список Case."""
    rng = random.Random(seed)
    cases = []
    for fn in contract["functions"]:
        for _ in range(per_function):
            pool = [rng.choice(BOUNDARY), rng.randrange(0, 100), rng.getrandbits(256)]
            addr_pool = [0, 0xA11CE, rng.getrandbits(160), ADDR_MAX]
            state = {v["name"]: _value(rng, v["type"], pool, addr_pool)
                     for v in contract["state"]}
            args = [_value(rng, t, pool, addr_pool) for t in fn["params"]]
            # отправитель в половине случаев совпадает с адресом из состояния:
            # иначе проверки вида require(msg.sender == owner) почти всегда откатывают
            stored = [state[v["name"]] for v in contract["state"] if v["type"] == "address"]
            sender = rng.choice(stored) if stored and rng.random() < 0.5 else rng.choice(addr_pool)
            cases.append(Case(fn["name"], sender, state, args))
    return cases
