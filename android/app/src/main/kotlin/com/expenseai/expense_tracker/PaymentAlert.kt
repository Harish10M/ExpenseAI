package com.expenseai.expense_tracker

internal object PaymentAlert {
    private val privateCode = Regex("(?i)\\b(otp|verification code|one.time.password|passcode|secret code|authentication code|code is)\\b")
    private val unposted = Regex("(?i)\\b(failed|declined|unsuccessful|pending|cancelled|canceled|reversed|scheduled|processing|payment request|requested|collect request|will be debited|will be deducted)\\b")
    private val amount = Regex("(?i)(₹|INR|Rs\\.?)\\s*[0-9]")
    private val transaction = Regex("(?i)\\b(paid|debited|credited|spent|payment|purchase|withdrawn|received|refund)\\b")
    private val sent = Regex("(?i)\\b(?:you )?sent\\s+(?:₹|INR|Rs\\.?)\\s*[0-9]")

    // Check all previews before falling back to shorter notification text.
    private val bankDebit = Regex("""(?i)(?:\b(?:debited|spent)\s+(?:(?:by|for|of)\s+)?(?:₹|rs\.?|inr)\s*\d+|(?:₹|rs\.?|inr)\s*[\d,.]+\s+(?:was\s+|has\s+been\s+)?(?:debited|spent)\b)""")
    private val commerce = Regex("""(?i)\b(?:cash\s+on\s+delivery|pay\s+(?:on|at)\s+delivery|cod|time\s+of\s+delivery|out\s+for\s+delivery|shipped|shipment|delivery\s+partner|payment\s+(?:is\s+)?due|amount\s+payable|pay\s+now|next\s+purchase|use\s+(?:promo\s+)?code|(?:get|earn|save)\s+(?:up\s+to\s+)?(?:₹|rs\.?|inr)\s*\d+)""")

    private val paymentApps = setOf("com.google.android.apps.nbu.paisa.user", "com.phonepe.app", "net.one97.paytm")

    fun body(pkg: String, title: String, short: String, expanded: String): String? {
        val allFields = "$title $short $expanded"
        if (privateCode.containsMatchIn(allFields) || unposted.containsMatchIn(allFields)) return null
        val shopping = commerce.containsMatchIn(allFields)
        for (body in listOf(expanded, short)) {
            if (body.isBlank() && short.isNotBlank()) continue
            val text = "$title $body"
            if (!amount.containsMatchIn(text)) continue
            if (shopping && !bankDebit.containsMatchIn(text)) continue
            if (transaction.containsMatchIn(text) ||
                (pkg in paymentApps && sent.containsMatchIn(text))) {
                return body
            }
        }
        return null
    }
}
