package com.expenseai.expense_tracker

fun main() {
    val gpay = "com.google.android.apps.nbu.paisa.user"
    val sms = "com.google.android.apps.messaging"
    for (amount in listOf(20, 100)) {
        val sent = "You sent ₹$amount to Fuel"
        check(PaymentAlert.body(gpay, "Google Pay", sent, "") == sent)
        for (app in listOf("com.phonepe.app", "net.one97.paytm")) {
            check(PaymentAlert.body(app, "Transfer", sent, "") == sent)
            check(PaymentAlert.body(app, "Payment request", sent, "") == null)
            check(PaymentAlert.body(app, "Processing", sent, "") == null)
        }
        check(PaymentAlert.body("other", "Chat", sent, "") == null)
        check(PaymentAlert.body(gpay, "Google Pay", sent, "Payment failed") == null)
        check(PaymentAlert.body(gpay, "Payment pending", sent, "") == null)
        check(PaymentAlert.body(gpay, "Google Pay", "New message", sent) == sent)
        val debit = "ICICI Bank Ac XX debited by Rs.$amount.00 at Fuel"
        check(PaymentAlert.body(sms, "ICICI", "New message", debit) == debit)
        check(PaymentAlert.body(sms, "ICICI", debit, "OTP 000000") == null)
        check(PaymentAlert.body(sms, "ICICI", debit, "") == debit)
    }
    val gmail = "com.google.android.gm"
    check(PaymentAlert.body(gmail, "Order shipped", "Payment ₹310", "At the time of delivery, check code. Price ₹310 Payment Cash on Delivery") == null)
    check(PaymentAlert.body(sms, "Offer", "Save ₹310 on your next purchase", "") == null)
    check(PaymentAlert.body(gmail, "Payment", "You paid ₹310 to AJIO", "") != null)
    check(PaymentAlert.body(sms, "ICICI Bank", "₹310 debited at Delivery Partner", "") != null)
    println("Payment alert checks passed")
}
