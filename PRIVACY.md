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
- **Optional 4-digit PIN:** If you set a PIN, only a salted PBKDF2-SHA256 hash is stored, in the OS Keychain / Keystore. Repeated wrong entries are locked out for an increasing time (30 seconds up to 1 hour). While the vault is locked, its lock settings and PIN cannot be changed or turned off.
- **Data folder (`Documents/StowSlip_app_data` or a folder you choose):** Every file in this folder that contains slip contents (QR payloads, barcode numbers, gift-card PINs) is encrypted with the same AES-256-GCM key. If you point the folder at a cloud-drive folder, your cloud provider receives encrypted files only. Because the key never leaves this device, those files **cannot be opened on another device** and are not a recoverable backup after uninstalling StowSlip or erasing the device. PNG and PDF slips that you explicitly export or print are not encrypted - treat them as cash.
- **No OS backup:** On Android, StowSlip opts out of Google cloud backup and device-to-device transfer, so the vault key and PIN hash are not copied off the device.
- **Imported card photos:** When you import a card image on Android or iOS, the temporary copy the system picker places in the app cache is deleted as soon as the code has been read.

## 3. Permissions (Least Privilege)

- **Photos (Add-Only):** Requested only when you tap **Save to Photos (Zero-EXIF)** so StowSlip can export a metadata-stripped PNG slip into your Photos library.
- **Biometrics (Face ID / Touch ID / BiometricPrompt):** Requested only when unlocking your encrypted Local Vault.
- **Camera:** Requested only when you tap **Live Camera Scan** or **Take Card Photo**. Frames are decoded on-device and are never stored or transmitted.
- **Network:** None. Release builds declare no `INTERNET` or `ACCESS_NETWORK_STATE` permission on Android and no network entitlement on macOS. The telemetry uploader bundled with the on-device barcode-scanning library is removed from the Android release build.
- **Documents / Printing:** Invoked strictly upon explicit user action via OS Documents/Files and AirPrint / Android Print Framework.

## 4. Data Deletion

Because all data remains strictly on your device, you can delete any individual slip inside the **Vault** tab or permanently remove all stored data at any time by uninstalling StowSlip.

## 5. Contact & Support

For privacy inquiries, visit `https://crispvanelabs.com/stowslip/support`.
