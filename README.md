

https://github.com/user-attachments/assets/e8d62d20-45ad-4156-82d3-c3e4b744c511

# Kharchu

Kharchu is an Android expense tracker that helps you decide how much you can spend before your next payday. It records supported payments, tracks shared bills and shows how a savings target changes your daily budget.

<p align="center">
  <a href="https://github.com/Harish10M/ExpenseAI/raw/refs/heads/main/docs/media/kharchu-promo.mp4">
    <img src="docs/media/kharchu-promo.jpg" width="240" alt="Watch Kharchu split a ₹900 pizza bill between two friends">
  </a>
</p>

<p align="center">
  <strong><a href="https://github.com/Harish10M/ExpenseAI/raw/refs/heads/main/docs/media/kharchu-promo.mp4">Watch or download the Android demo</a></strong> · 22 seconds · MP4 · 4.9 MB
</p>

## From payday to payday

Choose when your budget resets, enter the amount you have for the cycle and set an optional savings target. Kharchu accounts for recorded spending and upcoming bills when calculating your daily budget.

For example, with ₹8,500 left after bills, a ₹4,600 savings target leaves ₹3,900 to spend over 13 days. That works out to **₹300 a day**. The target is a planning tool. Kharchu never moves money.

## What you can do

- **Track expenses automatically.** Grant notification access to capture supported bank and UPI payments. You can also enter expenses manually, scan receipts or review an SMS import before saving it.
- **Split bills with friends.** Divide a payment equally, choose custom amounts or assign receipt items. Keep the original payment and count only your share toward spending.
- **Understand spending.** Explore daily charts and category totals in Stats. Search Activity by amount, date, source or review status.
- **Plan ahead.** Track monthly category limits, recurring bills, reminders and contributions to savings goals.
- **Protect your records.** Use a PIN or biometrics, work offline and sync pending expense changes when you reconnect.

## Inside the app

| Payday setup | Savings target | Activity |
|:---:|:---:|:---:|
| ![Choosing a payday](docs/screenshots/budget-cycle.png) | ![Daily budget with and without a savings target](docs/screenshots/budget-savings.png) | ![Transaction history and filters](docs/screenshots/redesign-activity.png) |

The video and screenshots use sample transactions. Kharchu supports light and dark themes.

## Development

Kharchu is built with Flutter and Provider. Supabase handles authentication and expense sync. Firebase supports Android distribution, and optional AI features help with receipt entry and savings goals.

| Directory | Contents |
|---|---|
| [lib](lib/) | Flutter screens, widgets, providers and services |
| [android](android/) | Android notification capture and home screen widgets |
| [supabase](supabase/) | Database migrations and backend functions |
| [test](test/) | Widget, business logic and backend tests |

See the [architecture overview](docs/ExpenseAI-HLD.md), [Firebase setup](FIREBASE_SETUP.md) and [release checklist](docs/Stage-1-Release-Checklist.md). The repository retains its original ExpenseAI name.

## License

[MIT](LICENSE)
