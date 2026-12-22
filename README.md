# paynova-app
# PayNova

PayNova is a Flutter demo app modeled after Google Pay, featuring UPI QR scanning, simulated payments, a chime sound effect, transaction receipts, and direct SMS payment notifications.

> **Disclaimer:** This is a **demo/educational project**. No real money is transferred.

## Features

- **Home Screen:** Quick actions for scanning QR codes, paying contacts, paying by phone number, checking balance, and viewing transaction history.
- **QR Code Scanner:** Parses standard `upi://` and `tez://` QR codes using `mobile_scanner`.
- **Simulated Payments:** Enter an amount, optional note, and a 4-digit UPI PIN sheet.
- **Success Chime:** Synthesizes a payment confirmation chime directly in Dart using `audioplayers`.
- **Transaction Receipts & History:** View detailed receipts with copyable transaction IDs.
- **Direct SMS Notification:** Optionally sends a demo payment SMS when a 10-digit mobile number is present in the UPI ID (`another_telephony` + `permission_handler`).

## Repository Structure

```text
paynova/
├── .github/
│   └── workflows/
│       └── build.yml      # GitHub Actions workflow to build the release APK
├── lib/
│   └── main.dart          # Complete Flutter application code
├── pubspec.yaml           # Flutter dependencies and project metadata
└── README.md
