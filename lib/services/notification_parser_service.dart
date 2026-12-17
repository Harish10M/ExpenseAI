import '../models/category.dart';

/// Result of salary detection (extends ParsedTransaction metadata).
class SalaryDetectionResult {
  final double amount;
  final String rawText;

  const SalaryDetectionResult({required this.amount, required this.rawText});
}

class ParsedTransaction {
  final double amount;
  final String merchant;
  final String rawText;
  final ExpenseCategory suggestedCategory;
  final bool isIncome;
  final String origin;
  final bool confident;

  static const apps = {
    'com.google.android.apps.nbu.paisa.user': 'Google Pay',
    'com.phonepe.app': 'PhonePe',
    'net.one97.paytm': 'Paytm',
    'com.csam.icici.bank.imobile': 'iMobile',
    'com.snapwork.hdfc': 'HDFC Bank',
    'com.axis.mobile': 'Axis Mobile',
    'com.sbi.lotusintouch': 'YONO SBI',
    'com.google.android.gm': 'Gmail',
    'com.google.android.apps.messaging': 'Google Messages',
    'com.samsung.android.messaging': 'Samsung Messages',
    'com.android.mms': 'Messages',
    'sms': 'SMS inbox',
  };

  const ParsedTransaction({
    required this.amount,
    required this.merchant,
    required this.rawText,
    required this.suggestedCategory,
    this.isIncome = false,
    this.origin = '',
    this.confident = false,
  });
}

class NotificationParserService {
  // ── OTP / verification codes → ignore entirely ───────────────────────────
  static final _otpPattern = RegExp(
    r'\b(otp|one.?time.?password|verification code|code is|is your otp|secret code|auth(?:entication)? code|passcode)\b',
    caseSensitive: false,
  );

  // Also applies to inbox imports and alerts already queued by Android.
  static final _bankDebit = RegExp(
    r'(?:\b(?:debited|spent)\s+(?:(?:by|for|of)\s+)?(?:₹|rs\.?|inr)\s*\d+|(?:₹|rs\.?|inr)\s*[\d,.]+\s+(?:was\s+|has\s+been\s+)?(?:debited|spent)\b)',
    caseSensitive: false,
  );

  static final _commerce = RegExp(
    r'\b(?:cash\s+on\s+delivery|pay\s+(?:on|at)\s+delivery|cod|time\s+of\s+delivery|out\s+for\s+delivery|shipped|shipment|delivery\s+partner|payment\s+(?:is\s+)?due|amount\s+payable|pay\s+now|next\s+purchase|use\s+(?:promo\s+)?code|(?:get|earn|save)\s+(?:up\s+to\s+)?(?:₹|rs\.?|inr)\s*\d+)',
    caseSensitive: false,
  );

  // A payment label or product price alone does not confirm a transfer.
  static final _posted = RegExp(
    r'\b(?:paid|debited|debit|spent|withdrawn|deducted|sent|successful(?:ly)?|completed|processed|approved)\b',
    caseSensitive: false,
  );

  static final _unpostedPayment = RegExp(
    r'\b(failed|declined|unsuccessful|pending|cancelled|canceled|reversed|scheduled|processing|payment request|requested|collect request|will be debited|will be deducted)\b',
    caseSensitive: false,
  );

  // ── Self-transfers & CC bill payments → ignore ───────────────────────────
  static final _selfTransferPattern = RegExp(
    r'\b(self transfer|transfer to self|own account|credit card bill|cc bill|cc payment|payment to (?:card|cc)|imps to self|neft to self|neftself|selfaccount)\b',
    caseSensitive: false,
  );

  // ── Noun uses of "debit" that are NOT transaction verbs ──────────────────
  // e.g. "debit card", "debit a/c", "debit account" — strip before verb check
  static final _nounDebitPattern = RegExp(
    r'\bdebit\s+(?:card|a\/c|ac|account|mandate)\b',
    caseSensitive: false,
  );

  // ── Credit keywords → skip or mark as income ────────────────────────────
  static final _creditPattern = RegExp(
    r'\b(credited|credit|received|added|refund|cashback|deposited|reversed|salary credited|pay credit|payroll)\b',
    caseSensitive: false,
  );

  // ── Debit keywords (used against noun-stripped text) ─────────────────────
  static final _debitPattern = RegExp(
    r'\b(debited|spent|paid|payment|purchase|withdrawn|deducted|debit|sent)\b',
    caseSensitive: false,
  );

  // ── Strong credit-priority keywords (beat debit even if both present) ────
  // e.g. a salary SMS that also mentions "debit card" should be treated as income
  static final _strongCreditPattern = RegExp(
    r'\b(salary|payroll|refund|cashback|reversed|pay credit|salary credited)\b',
    caseSensitive: false,
  );

  // ── Known SMS client packages ─────────────────────────────────────────────
  static const _smsPackages = {
    'com.google.android.apps.messaging',
    'com.samsung.android.messaging',
    'com.android.mms',
    'com.google.android.gm',   // Gmail forwarded bank alerts
    'com.oneplus.mms',
    'com.lge.message',
    'com.htc.sense.mms',
  };

  static final _amountPatterns = [
    RegExp(r'(?:Rs\.?|INR|₹)\s*([\d,]+(?:\.\d{1,2})?)', caseSensitive: false),
    RegExp(r'([\d,]+(?:\.\d{1,2})?)\s*(?:Rs\.?|INR|₹)', caseSensitive: false),
  ];

  static final _merchantPatterns = [
    RegExp(r'\bat\s+([A-Za-z0-9 &\-_\.]+?)(?:\s+on|\s+via|\s+for|\.|,|$)',
        caseSensitive: false),
    RegExp(
        r'\bto\s+([A-Za-z0-9 &\-_\.@]+?)(?:\s+on|\s+via|\s+for|\s+from|\.|,|$)',
        caseSensitive: false),
    RegExp(r'paid\s+to\s+([A-Za-z0-9@._\-]+)', caseSensitive: false),
    RegExp(r'sent\s+to\s+([A-Za-z0-9@._\-]+)', caseSensitive: false),
    // Bank SMS: "towards [Merchant]" (HDFC, SBI, Axis, ICICI SMS formats)
    RegExp(
        r'\btowards\s+([A-Za-z0-9 &\-_\.]+?)(?:\s+on|\s+via|\s+for|\.|,|$)',
        caseSensitive: false),
    RegExp(r'VPA[:\s]+([A-Za-z0-9@._\-]+)', caseSensitive: false),
  ];

  // ── Income merchant patterns (sender name) ───────────────────────────────
  static final _incomeFromPattern = RegExp(
    r'\bfrom\s+([A-Za-z0-9 &\-_\.@]+?)(?:\s+on|\s+via|\s+to|\.|,|$)',
    caseSensitive: false,
  );

  static final _icicIDebitPattern = RegExp(
    r'(?:debited|debit)\s+(?:for|of|with)?\s*(?:Rs\.?|₹|INR)\s*([\d,]+(?:\.\d{1,2})?)\s+at\s+(.+?)(?:\s+on|\.|$)',
    caseSensitive: false,
  );

  // Updated to include Google Pay's "Sent" / "You sent" language
  static final _paytmPaidPattern = RegExp(
    r'(?:You paid|Paid|Payment of|You sent|Sent)\s+(?:Rs\.?|₹|INR)?\s*([\d,]+(?:\.\d{1,2})?)\s+(?:Rs\.?|₹|INR)?\s*to\s+(.+?)(?:\.|$)',
    caseSensitive: false,
  );

  static final _upiDebitPattern = RegExp(
    r'Debited\s+(?:Rs\.?|₹|INR)\s*([\d,]+(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static ParsedTransaction? parse({
    required String title,
    required String body,
    required String packageName,
  }) {
    final text = '$title $body';

    // ── Guard 1: OTP / verification notifications → always ignore ────────
    if (_otpPattern.hasMatch(text) ||
        _unpostedPayment.hasMatch(text) ||
        (_commerce.hasMatch(text) && !_bankDebit.hasMatch(text))) return null;

    // ── Guard 2: Self-transfers & CC bill payments → ignore ──────────────
    if (_selfTransferPattern.hasMatch(text)) return null;

    // ── Determine if this is income or expense ───────────────────────────
    final isCredit = _creditPattern.hasMatch(text);

    // Strip noun uses of "debit" (e.g. "debit card", "debit a/c") before
    // checking for debit *verbs* to fix the salary/refund collision bug.
    final textForDebitCheck = text.replaceAll(_nounDebitPattern, '');
    final isDebit = _debitPattern.hasMatch(textForDebitCheck);

    // Strong credit keywords (salary, refund, cashback) take priority even
    // when leftover debit verbs are present — avoids salary logged as expense.
    if (_strongCreditPattern.hasMatch(text) && !_debitPattern.hasMatch(text.replaceAll(_nounDebitPattern, '').replaceAll(RegExp(r'\b(transaction|transfer|deducted)\b', caseSensitive: false), ''))) {
      return _parseIncome(text);
    }

    // If only credit keywords found → income
    // If neither found → skip (not a transaction notification)
    if (isCredit && !isDebit) {
      return _parseIncome(text);
    }

    if (!isDebit || !_posted.hasMatch(textForDebitCheck)) return null;

    // ── Parse as expense ─────────────────────────────────────────────────
    double? amount;
    String merchant = 'Unknown';

    final isSmsPackage = _smsPackages.contains(packageName);

    if (packageName.contains('icici')) {
      final result = _parseICICI(text);
      amount = result.$1;
      if (result.$2 != null) merchant = result.$2!;
    } else if (packageName.contains('paytm') ||
        packageName.contains('phonepe') ||
        packageName.contains('paisa') ||
        packageName.contains('amazon')) {
      final result = _parseUPI(text);
      amount = result.$1;
      if (result.$2 != null) merchant = result.$2!;
    } else if (isSmsPackage) {
      // Dedicated bank SMS parsing (Google Messages, Samsung Messages, etc.)
      // First try ICICI-style, then UPI-style, then generic
      var result = _parseICICI(text);
      amount = result.$1;
      if (result.$2 != null) merchant = result.$2!;
      if (amount == null) {
        final upiResult = _parseUPI(text);
        amount = upiResult.$1;
        if (upiResult.$2 != null) merchant = upiResult.$2!;
      }
    }

    amount ??= _extractAmount(text);
    if (merchant == 'Unknown') {
      merchant = _extractMerchant(text) ?? 'Unknown';
    }

    if (amount == null || amount <= 0) return null;

    merchant = _cleanMerchant(merchant);

    // Package identity is a hint. Require a completed transfer and one amount.
    final trusted = ParsedTransaction.apps.containsKey(packageName) &&
        !_smsPackages.contains(packageName) && packageName != 'sms';
    final bankMessage = isSmsPackage && packageName != 'com.google.android.gm' &&
        _bankDebit.hasMatch(text) &&
        RegExp(r'\b(?:upi|utr|rrn|bank|a/c)\b', caseSensitive: false).hasMatch(text);
    final singleAmount = _amountPatterns.first.allMatches(text)
        .map((m) => _parseAmount(m.group(1))).toSet().length == 1;
    final certain = merchant.isNotEmpty && merchant != 'Unknown' &&
        singleAmount && (trusted || bankMessage) &&
        RegExp(r'\b(paid|sent|debited|spent|withdrawn|deducted)\b',caseSensitive:false).hasMatch(text);

    return ParsedTransaction(
      amount: amount,
      merchant: merchant,
      rawText: text,
      suggestedCategory: _guessCategory(merchant, text),
      isIncome: false,
      origin: packageName,
      confident: certain,
    );
  }

  // ── Income parser ────────────────────────────────────────────────────────
  static ParsedTransaction? _parseIncome(String text) {
    final amount = _extractAmount(text);
    if (amount == null || amount <= 0) return null;

    // Try to get sender name from "from Rahul" or "from Rahul@upi"
    final fromMatch = _incomeFromPattern.firstMatch(text);
    String merchant = fromMatch?.group(1)?.trim() ?? 'Income';
    merchant = _cleanMerchant(merchant);

    return ParsedTransaction(
      amount: amount,
      merchant: merchant,
      rawText: text,
      suggestedCategory: ExpenseCategory.other,
      isIncome: true,
    );
  }

  static (double?, String?) _parseICICI(String text) {
    final match = _icicIDebitPattern.firstMatch(text);
    if (match != null) {
      return (_parseAmount(match.group(1)), match.group(2)?.trim());
    }
    return (null, null);
  }

  static (double?, String?) _parseUPI(String text) {
    var match = _paytmPaidPattern.firstMatch(text);
    if (match != null) {
      return (_parseAmount(match.group(1)), match.group(2)?.trim());
    }
    match = _upiDebitPattern.firstMatch(text);
    if (match != null) {
      return (_parseAmount(match.group(1)), _extractMerchant(text));
    }
    return (null, null);
  }

  static double? _extractAmount(String text) {
    for (final pattern in _amountPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) return _parseAmount(match.group(1));
    }
    return null;
  }

  static String? _extractMerchant(String text) {
    for (final pattern in _merchantPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final m = match.group(1)?.trim();
        if (m != null && m.length > 1) return m;
      }
    }
    return null;
  }

  static double? _parseAmount(String? raw) {
    if (raw == null) return null;
    return double.tryParse(raw.replaceAll(',', '').trim());
  }

  static String _cleanMerchant(String merchant) {
    merchant = merchant.replaceAll(RegExp(r'@\w+'), '').trim();
    return merchant
        .split(' ')
        .map((w) => w.isEmpty
            ? w
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ')
        .trim();
  }

  static ExpenseCategory _guessCategory(String merchant, String text) {
    final combined = '$merchant $text'.toLowerCase();

    if (_matches(combined, [
      'swiggy',
      'zomato',
      'cafe',
      'restaurant',
      'food',
      'pizza',
      'burger',
      'hotel',
      'kitchen',
      'eat',
      'dining',
      'biryani',
      'coffee',
      'chai',
      'bakery',
      'dhaba'
    ])) return ExpenseCategory.food;

    if (_matches(combined, [
      'uber',
      'ola',
      'rapido',
      'metro',
      'bus',
      'train',
      'irctc',
      'petrol',
      'fuel',
      'parking',
      'toll',
      'cab',
      'auto',
      'transport',
      'airways',
      'airline',
      'flight',
      'indigo',
      'spicejet'
    ])) return ExpenseCategory.transport;

    if (_matches(combined, [
      'netflix',
      'prime',
      'hotstar',
      'spotify',
      'youtube',
      'game',
      'cinema',
      'pvr',
      'inox',
      'bookmyshow',
      'entertainment',
      'subscription'
    ])) return ExpenseCategory.entertainment;

    if (_matches(combined, [
      'amazon',
      'flipkart',
      'myntra',
      'meesho',
      'shop',
      'store',
      'mall',
      'market',
      'ajio',
      'nykaa',
      'shopping'
    ])) return ExpenseCategory.shopping;

    if (_matches(combined, [
      'electricity',
      'bill',
      'water',
      'gas',
      'recharge',
      'mobile',
      'broadband',
      'wifi',
      'dth',
      'airtel',
      'jio',
      'bsnl',
      'tata',
      'bescom',
      'utility'
    ])) return ExpenseCategory.bills;

    if (_matches(combined, [
      'hospital',
      'clinic',
      'pharmacy',
      'medicine',
      'doctor',
      'health',
      'apollo',
      'medplus',
      'lab',
      'diagnostic',
      'dental',
      'gym',
      'fitness'
    ])) return ExpenseCategory.health;

    if (_matches(combined, [
      'school',
      'college',
      'course',
      'udemy',
      'book',
      'education',
      'tuition',
      'university',
      'fees',
      'library'
    ])) return ExpenseCategory.education;

    return ExpenseCategory.other;
  }

  // ── Salary detection patterns ─────────────────────────────────────────────
  static final _salaryPatterns = [
    RegExp(r'\b(salary|payroll|credited by employer|salary credited|pay credit)\b',
        caseSensitive: false),
    RegExp(r'\b(sal(?:ary)?[\s\-_]?cred(?:it)?)\b', caseSensitive: false),
  ];

  /// Returns a [SalaryDetectionResult] if the notification looks like a salary
  /// credit, otherwise null.  Works on the combined title+body text.
  static SalaryDetectionResult? detectSalary({
    required String title,
    required String body,
  }) {
    final text = '$title $body';
    final isSalary = _salaryPatterns.any((p) => p.hasMatch(text));
    if (!isSalary) return null;

    // Must also be a credit event (amount flowing in)
    if (!_creditPattern.hasMatch(text)) return null;

    final amount = _extractAmount(text);
    if (amount == null || amount <= 0) return null;

    return SalaryDetectionResult(amount: amount, rawText: text);
  }

  static bool _matches(String text, List<String> keywords) =>
      keywords.any((k) => text.contains(k));
}
