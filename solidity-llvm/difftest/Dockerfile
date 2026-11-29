# образ для стороны «наш IR» дифференциального теста: компилятор + clang,
# чтобы собрать исполнимый модуль (--emit-exec) вместе с рантаймом в обычную программу.
#
# сборка (из корня solidity-llvm, после сборки основного образа):
#   docker build -t solidity-llvm .
#   docker build -t solidity-llvm-difftest -f difftest/Dockerfile difftest
FROM solidity-llvm

ARG DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends clang-18 \
    && rm -rf /var/lib/apt/lists/*

COPY runtime.c /opt/difftest/runtime.c
ENTRYPOINT []
