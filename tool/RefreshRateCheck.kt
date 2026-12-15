package com.expenseai.expense_tracker

// Standalone JVM checks. Compile together with UiRefreshRate.kt.
fun main() {
    check(preferredUiRate(emptySequence()) == 0f)
    check(preferredUiRate(sequenceOf(59.94f, 60f)) == 0f)
    check(preferredUiRate(sequenceOf(90f, 60f)) == 90f)
    check(preferredUiRate(sequenceOf(60f, 119.88f, 90f)) == 119.88f)
    check(preferredUiRate(sequenceOf(144f, 120f, 60f, 90f)) == 120f)
    check(preferredUiRate(sequenceOf(144f, 60f)) == 0f)
    println("All six refresh-rate checks passed")
}
