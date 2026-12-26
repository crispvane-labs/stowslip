# Privacy Policy — StowSlip

**Effective Date:** 26 December 2026  
**Public Documentation URL:** `https://crispvanelabs.com/stowslip/privacy`

## 1. Zero-PII & 100% On-Device Architecture

StowSlip is a local-first, non-custodial emergency QR code and 1D retail barcode utility. All slip creation, currency formatting, PNG metadata stripping, vector PDF generation, and AES-256-GCM vault encryption occur exclusively on your device.

- **No Data Collection:** StowSlip does not collect, store, transmit, or sell personal information, financial account credentials, gift-card numbers, PINs, analytics, or advertising identifiers.
- **No Cloud Servers or Third-Party Tracking:** StowSlip contains zero advertising SDKs, zero analytics SDKs, and zero remote telemetry endpoints.
- **No Automated Decision-Making (Australian Privacy Act APP 1.7–1.9):** StowSlip performs no automated profiling or server-side automated decision-making.

## 2. On-Device Storage & Biometric Protection

- When you save a slip to the optional **Local Vault**, StowSlip encrypts the slip payload locally using **AES-256-GCM** with a random 256-bit key stored in your operating system's hardware-backed secure storage (iOS Keychain / Android Keystore).
- Access to the Local Vault is gated by iOS Face ID / Touch ID or Android BiometricPrompt (with OS screen-lock fallback). Biometric templates never leave your device's secure enclave.

## 3. Permissions (Least Privilege)

- **Photos (Add-Only):** Requested only when you tap **Save to Photos (Zero-EXIF)** so StowSlip can export a metadata-stripped PNG slip into your Photos library.
- **Biometrics (Face ID / Touch ID / BiometricPrompt):** Requested only when unlocking your encrypted Local Vault.
- **Documents / Printing:** Invoked strictly upon explicit user action via OS Documents/Files and AirPrint / Android Print Framework.

## 4. Data Deletion

Because all data remains strictly on your device, you can delete any individual slip inside the **Vault** tab or permanently remove all stored data at any time by uninstalling StowSlip.

## 5. Contact & Support

For privacy inquiries, visit `https://crispvanelabs.com/stowslip/support`.
