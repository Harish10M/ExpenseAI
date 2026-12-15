package com.expenseai.expense_tracker

/** Keep the panel's exact nominal rate (e.g. 119.88 Hz). Zero delegates to Android. */
internal fun preferredUiRate(rates: Sequence<Float>): Float =
    rates.filter { it > 60.5f && it <= 120.5f }.maxOrNull() ?: 0f
