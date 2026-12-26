# Security Policy — StowSlip

**Baseline Date:** 26 December 2026  
**Public Support URL:** `https://crispvanelabs.com/stowslip/support`

## Security Architecture

- **Non-Custodial Local-First Design:** StowSlip never holds, transmits, or clears user funds.
- **Authenticated Encryption at Rest:** Local Vault records are encrypted using AES-256-GCM (`cryptography`) with 256-bit random keys persisted exclusively in OS Keychain / Keystore (`flutter_secure_storage`).
- **Biometric Access Gate:** Vault viewing and searching require Face ID / Touch ID / Android BiometricPrompt with configurable lock-on-background timeout.
- **Zero-EXIF Export Hygiene:** Exported PNG slips strip all ancillary metadata chunks (`tEXt`, `iTXt`, `zTXt`, `eXIf`, `tIME`, `pHYs`, `iCCP`), preserving only critical PNG image chunks (`IHDR`, `PLTE`, `IDAT`, `IEND`, `tRNS`).
- **Printable Cash-Equivalent Caution:** Optional gift-card PINs are masked by default on-screen and omitted from printed paper slips.

## Reporting a Vulnerability (EU CRA Art. 14 Aligned)

If you discover a security vulnerability in StowSlip:

1. **Do not** open a public issue containing exploit details, real voucher numbers, or sensitive payloads.
2. Submit a private report via `https://crispvanelabs.com/stowslip/support` or GitHub Private Vulnerability Reporting once enabled.
3. **Target Response Timelines:**
   - Initial acknowledgment: within **24 hours** for actively exploited vulnerabilities and within **72 hours** for standard reports.
   - Remediation and coordinated disclosure: prioritized based on severity.
