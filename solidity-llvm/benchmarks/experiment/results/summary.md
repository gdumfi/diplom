# Сравнительный эксперимент: обнаружение reentrancy

Файлов: 115. Вердикт «уязвим» у каждого инструмента определён в `tool_*.sh`. В скобках 95 %-й интервал Уилсона.

## Парный корпус (истина проверена исполнением)

Уязвимых: 10, безопасных: 19.

| Инструмент | Найдено уязвимых | Ложных на безопасных | Не обработано | Точность |
|---|---|---|---|---|
| анализатор | 8 из 10 (0.49–0.94) | 5 из 19 (0.12–0.49) | 0 | 0.615 |
| анализатор и KLEE | 8 из 10 (0.49–0.94) | 1 из 19 (0.01–0.25) | 0 | 0.889 |
| Slither | 10 из 10 (0.72–1.00) | 9 из 19 (0.27–0.68) | 0 | 0.526 |
| Mythril | 9 из 10 (0.60–0.98) | 12 из 19 (0.41–0.81) | 0 | 0.429 |

Ошибки, анализатор: 03_partial_checked_safe, 05_mutex_status_vuln, 07_cross_function_vuln, 11_refund_excess_safe, 17_owner_only_safe, 18_trusted_recipient_safe, 19_external_flag_safe.

Ошибки, анализатор и KLEE: 05_mutex_status_vuln, 07_cross_function_vuln, 19_external_flag_safe.

Ошибки, Slither: 03_partial_checked_safe, 04_mutex_bool_safe, 05_mutex_status_safe, 06_mutex_modifier_safe, 07_cross_function_safe, 15_inherited_guard_safe, 17_owner_only_safe, 18_trusted_recipient_safe, 19_external_flag_safe.

Ошибки, Mythril: 03_partial_checked_safe, 04_mutex_bool_safe, 05_mutex_status_safe, 06_mutex_modifier_safe, 07_cross_function_safe, 09_auction_refund_vuln, 11_refund_excess_safe, 12_zero_value_hook_safe, 13_unrelated_effect_safe, 15_inherited_guard_safe, 17_owner_only_safe, 18_trusted_recipient_safe, 19_external_flag_safe.

## Отложенный набор (истина проверена исполнением)

Уязвимых: 12, безопасных: 12.

| Инструмент | Найдено уязвимых | Ложных на безопасных | Не обработано | Точность |
|---|---|---|---|---|
| анализатор | 8 из 12 (0.39–0.86) | 5 из 12 (0.19–0.68) | 0 | 0.615 |
| анализатор и KLEE | 6 из 12 (0.25–0.75) | 0 из 12 (0.00–0.24) | 0 | 1.000 |
| Slither | 12 из 12 (0.76–1.00) | 6 из 12 (0.25–0.75) | 0 | 0.667 |
| Mythril | 2 из 12 (0.05–0.45) | 2 из 12 (0.05–0.45) | 0 | 0.500 |

Ошибки, анализатор: h01_bank_close_vuln, h02_auction_reclaim_safe, h03_raffle_prize_safe, h06_staking_rewards_vuln, h08_tipjar_cashout_safe, h09_crowdfund_refund_safe, h10_tickets_batch_vuln, h12_market_payout_vuln, h13_subscription_cancel_safe.

Ошибки, анализатор и KLEE: h01_bank_close_vuln, h06_staking_rewards_vuln, h07_dividend_claim_vuln, h10_tickets_batch_vuln, h11_cashback_hook_vuln, h12_market_payout_vuln.

Ошибки, Slither: h02_auction_reclaim_safe, h06_staking_rewards_safe, h07_dividend_claim_safe, h08_tipjar_cashout_safe, h09_crowdfund_refund_safe, h13_subscription_cancel_safe.

Ошибки, Mythril: h02_auction_reclaim_vuln, h03_raffle_prize_vuln, h04_escrow_refund_vuln, h05_vesting_release_vuln, h06_staking_rewards_vuln, h07_dividend_claim_vuln, h08_tipjar_cashout_safe, h09_crowdfund_refund_vuln, h10_tickets_batch_vuln, h11_cashback_hook_vuln, h12_market_payout_vuln, h14_donation_sweep_safe.

## Корпус 0.8 (авторская разметка)

Уязвимых: 8, безопасных: 23.

| Инструмент | Найдено уязвимых | Ложных на безопасных | Не обработано | Точность |
|---|---|---|---|---|
| анализатор | 8 из 8 (0.68–1.00) | 1 из 23 (0.01–0.21) | 0 | 0.889 |
| анализатор и KLEE | 8 из 8 (0.68–1.00) | 0 из 23 (0.00–0.14) | 0 | 1.000 |
| Slither | 6 из 8 (0.41–0.93) | 2 из 23 (0.02–0.27) | 0 | 0.750 |
| Mythril | 4 из 8 (0.22–0.78) | 5 из 23 (0.10–0.42) | 0 | 0.444 |

Ошибки, анализатор: r3_reentrancy_partial.

Ошибки, Slither: r3_reentrancy_partial, s3_nonreentrant, xc1_cross_contract_vuln, xc3_cross_contract_unresolved.

Ошибки, Mythril: au1_auction_refund_vuln, f1_internal_value0_safe, r2_reentrancy_scalar, r3_reentrancy_partial, s3_nonreentrant, v1_eqlock_safe, xc1_cross_contract_vuln, xc2_cross_contract_safe, xc3_cross_contract_unresolved.

## SmartBugs, reentrancy (сторонняя разметка, только уязвимые)

Уязвимых: 31, безопасных: 0.

| Инструмент | Найдено уязвимых | Ложных на безопасных | Не обработано | Точность |
|---|---|---|---|---|
| анализатор | 29 из 31 (0.79–0.98) | — | 1 | 1.000 |
| анализатор и KLEE | 29 из 31 (0.79–0.98) | — | 1 | 1.000 |
| Slither | 29 из 31 (0.79–0.98) | — | 2 | 1.000 |
| Mythril | 22 из 31 (0.53–0.84) | — | 0 | 1.000 |

Ошибки, анализатор: modifier_reentrancy, spank_chain_payment (не обработан).

Ошибки, анализатор и KLEE: modifier_reentrancy, spank_chain_payment (не обработан).

Ошибки, Slither: reentrancy_bonus (не обработан), reentrancy_cross_function (не обработан).

Ошибки, Mythril: 0x01f8c4e3fa3edeb29e514cba738d87ce8c091d3f, 0x4320e6f8c05b27ab4707cd1f6d5ce6f3e4b3a5a1, 0x627fa62ccbb1c1b04ffaecd72a53e37fc0e17839, 0x7541b76cb60f4c60af330c208b0623b7f54bf615, 0x7b368c4e805c3870b6c49a3f1f49f69af8662cf3, 0x93c32845fae42c83a70e5f06214c8433665c2ab5, 0xcead721ef5b11f1a7b530171aab69b16c5e66b6e, 0xf015c35649c82f5467c9c74b7f28ee67665aad68, spank_chain_payment.

## Время на один файл, секунды

| Инструмент | Медиана | 90-й процентиль | Максимум | Всего |
|---|---|---|---|---|
| анализатор | 0.51 | 0.56 | 0.72 | 45 |
| KLEE, на одну функцию | 0.23 | 4.73 | 55.44 | 133 |
| Slither | 0.74 | 0.81 | 4.51 | 88 |
| Mythril | 55.17 | 130.50 | 261.11 | 6613 |

## Необработанные файлы

| Инструмент | Файл | Причина |
|---|---|---|
| анализатор | spank_chain_payment.sol | error: 220:26: expected simple type (uint256/bool/address), got KwMapping |
| Slither | reentrancy_bonus.sol | нет вывода |
| Slither | reentrancy_cross_function.sol | нет вывода |
