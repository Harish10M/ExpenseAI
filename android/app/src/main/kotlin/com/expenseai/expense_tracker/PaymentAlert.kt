package com.expenseai.expense_tracker

internal object PaymentAlert {
    private val privateCode = Regex("(?i)\\b(otp|verification code|one.time.password|passcode|secret code|authentication code|code is)\\b")
    private val unposted = Regex("(?i)\\b(failed|declined|unsuccessful|pending|cancelled|canceled|reversed|scheduled|processing|payment request|requested|collect request|will be debited|will be deducted)\\b")
    private val amount = Regex("(?i)(₹|INR|Rs\\.?)\\s*[0-9]")
    private val transaction = Regex("(?i)\\b(paid|debited|credited|spent|payment|purchase|withdrawn|received|refund)\\b")
    private val sent = Regex("(?i)\\b(?:you )?sent\\s+(?:₹|INR|Rs\\.?)\\s*[0-9]")

    private val paymentApps = setOf("com.google.android.apps.nbu.paisa.user", "com.phonepe.app", "net.one97.paytm")

    fun body(pkg: String, title: String, short: String, expanded: String): String? {
        val allFields = "$title $short $expanded"
        if (privateCode.containsMatchIn(allFields) || unposted.containsMatchIn(allFields)) return null
        for (body in listOf(expanded, short)) {
            if (body.isBlank() && short.isNotBlank()) continue
            val text = "$title $body"
            if (!amount.containsMatchIn(text)) continue
            if (transaction.containsMatchIn(text) ||
                (pkg in paymentApps && sent.containsMatchIn(text))) {
                return body
            }
        }
        return null
    }
}
