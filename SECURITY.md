# Security Policy — StowSlip

**Baseline Date:** 26 December 2026  
**Public Support URL:** `https://crispvanelabs.com/stowslip/support`

## Security Architecture

- **Non-Custodial Local-First Design:** StowSlip never holds, transmits, or clears user funds.
- **Authenticated Encryption at Rest:** Local Vault records are encrypted using AES-256-GCM (`cryptography`) with 256-bit random keys persisted exclusively in OS Keychain / Keystore (`flutter_secure_storage`).
- **Encrypted Data Folder:** The active-slip cache and the `stowslip_all_data.json` bundle written to the data folder (including a user-chosen cloud-drive folder) are AES-256-GCM envelopes under the same device-bound key. Slip contents are never written in plaintext; plaintext files left by v1.0.0 are replaced on first launch. The key is not exported, so data-folder files are not portable between devices.
- **Vault Write Safety:** The vault file is written atomically (temp file + rename). A vault file that cannot be decrypted is copied to `stowslip_vault.enc.unreadable-<timestamp>` before it is replaced, and is never silently overwritten.
- **Biometric Access Gate:** Vault viewing and searching require Face ID / Touch ID / Android BiometricPrompt with configurable lock-on-background timeout.
- **Optional 4-Digit PIN:** Stored as a salted PBKDF2-SHA256 hash (100,000 iterations) in OS Keychain / Keystore. Attempts are counted before verification and persisted; after 4 wrong entries each further failure locks PIN entry for 30 s, doubling to a 1 hour cap. A 4-digit PIN is a convenience lock, not a substitute for the device screen lock.
- **Lock Integrity:** While the vault is locked, disabling a lock, lengthening the auto-lock timeout, or setting, changing, or removing the PIN is refused until the user authenticates.
- **Air-Gapped Release Builds:** The Android release manifest removes `INTERNET` and `ACCESS_NETWORK_STATE` and strips the Google `datatransport` components pulled in by ML Kit; macOS release entitlements contain no network entitlement; `lib/` contains no HTTP or socket code. `test/audit_regression_test.dart` enforces all three.
- **No OS Backup:** `android:allowBackup="false"` plus data-extraction rules exclude all app data from cloud backup and device transfer.
- **Zero-EXIF Export Hygiene:** Exported PNG slips strip all ancillary metadata chunks (`tEXt`, `iTXt`, `zTXt`, `eXIf`, `tIME`, `pHYs`, `iCCP`), preserving only critical PNG image chunks (`IHDR`, `PLTE`, `IDAT`, `IEND`, `tRNS`).
- **Printable Cash-Equivalent Caution:** Optional gift-card PINs are masked by default on-screen and omitted from printed paper slips.

## Release Checklist

1. Sign release builds with a private release keystore (the template project signs `release` with the debug key, which must not be shipped to a store).
2. Build on a clean CI runner at a neutral path; the Dart AOT snapshot embeds the absolute path of the build directory. Point `PUB_CACHE` at a neutral directory as well: the macOS binary embeds the package-cache path through plugin sources.
3. Verify the built APK: `apkanalyzer manifest permissions <apk>` must not list `android.permission.INTERNET` or `android.permission.ACCESS_NETWORK_STATE`.

## Reporting a Vulnerability (EU CRA Art. 14 Aligned)

If you discover a security vulnerability in StowSlip:

1. **Do not** open a public issue containing exploit details, real voucher numbers, or sensitive payloads.
2. Submit a private report via `https://crispvanelabs.com/stowslip/support` or GitHub Private Vulnerability Reporting once enabled.
3. **Target Response Timelines:**
   - Initial acknowledgment: within **24 hours** for actively exploited vulnerabilities and within **72 hours** for standard reports.
   - Remediation and coordinated disclosure: prioritized based on severity.
