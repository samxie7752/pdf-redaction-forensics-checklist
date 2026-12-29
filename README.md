# PDF Redaction Forensics Checklist

A practical, tool-agnostic CLI and engineering checklist to verify that a redacted PDF **truly destroyed** sensitive text and hidden metadata before you send bank statements, payslips, tax forms, or legal filings.

> **Why this repo exists:** Most "fake redaction" leaks happen because a black rectangle only covers selectable text visually—or because incremental revisions, thumbnails, XMP packets, or hidden OCG layers stay inside the file.

---

## 60-Second Quick Check (Before You Hit Send)

1. **Copy-paste test**: Open the final PDF, press `Cmd+A` (macOS) or `Ctrl+A` (Windows/Linux), copy, and paste into a plain-text editor. Search for every sensitive number you meant to remove.
2. **Text layer check**:
   ```bash
   pdftotext redacted.pdf - | grep -iE "123-45-6789|DE89|secret-term"
   ```
   *(Expected: **no output**.)*
3. **Revision history check**:
   ```bash
   grep -ao '%%EOF' redacted.pdf | wc -l
   ```
   *(Expected: **`1`**. If `> 1`, older revisions may still live inside the file.)*
4. **Metadata check**:
   ```bash
   exiftool redacted.pdf
   ```
   *(Look for lingering `Author`, `Creator`, `Producer`, `Title`, `Subject`, `Keywords`, dates, and `XMP` blocks.)*

Or run the included read-only script:

```bash
chmod +x verify-redaction.sh
./verify-redaction.sh redacted.pdf "123-45-6789" "DE89 3704"
```

---

## The 5 Hidden PDF Leak Vectors

| # | Leak Vector | PDF Keys / Markers | How to Detect | How to Eliminate |
|---|---|---|---|---|
| 1 | **Selectable text under black boxes** | Text ops (`BT` ... `Tj` / `TJ` ... `ET`) beneath painted rectangles (`re f`) | `Cmd+A` copy-paste or `pdftotext` | True redaction tool or rasterize redacted pages into flat bitmaps |
| 2 | **Incremental update revisions** | Multiple `%%EOF` trailers | `grep -ao '%%EOF' file.pdf \| wc -l` | Rebuild inside a brand-new PDF container (do not incremental-save) |
| 3 | **Info, XMP & private app data** | `/Info`, `/Metadata` (XMP XML), `/PieceInfo` | `exiftool file.pdf` / `grep -a '/Metadata'` | Strip `/Info` + XMP + `/PieceInfo` and reset Producer/dates |
| 4 | **Annotations, forms, thumbnails & attachments** | `/Annots`, `/AcroForm`, `/Outlines`, `/Thumb`, `/EmbeddedFiles`, `/JavaScript`, `/AA` | `qpdf --check file.pdf` + marker scan | Remove structural dictionaries during container rebuild |
| 5 | **Hidden Optional Content Groups (OCG layers)** | `/OCProperties`, `/OCGs` | `grep -a '/OCProperties' file.pdf` | Flatten/rasterize **every** page (Paranoid Full-Flatten) |

---

## Installing CLI Verification Tools

- **macOS (Homebrew)**:
  ```bash
  brew install poppler exiftool qpdf
  ```
- **Ubuntu / Debian**:
  ```bash
  sudo apt-get update && sudo apt-get install -y poppler-utils libimage-exiftool-perl qpdf
  ```

---

## Step-by-Step CLI Verification Cookbook

### 1. Search extracted text for leaked terms (Poppler)
```bash
pdftotext -layout redacted.pdf - | grep -niF "sensitive-phrase"
```
Zero matches means no extractable text layer contains that string.

### 2. Inspect hidden metadata & XMP streams (ExifTool)
```bash
exiftool -a -u -g1 redacted.pdf
```
Review `PDF`, `XMP`, and `File` groups for author names, software paths, original titles, or timestamps.

### 3. Check container structure & linearization (qpdf)
```bash
qpdf --check redacted.pdf
```
For deeper manual inspection (read-only), you can decompress streams into a temporary QDF file in a private local folder:
```bash
qpdf --qdf --object-streams=disable redacted.pdf /tmp/inspect-redacted.qdf
grep -aoE '/(Metadata|Annots|AcroForm|Thumb|EmbeddedFiles|JavaScript|OCProperties|PieceInfo)\b' /tmp/inspect-redacted.qdf | sort | uniq -c
rm -f /tmp/inspect-redacted.qdf
```

---

## Safe Redaction Methods Compared

- **Drawing black rectangles in basic PDF viewers**: **UNSAFE** — underlying text remains extractable.
- **macOS Preview (`Tools → Redact`)**: Destroys selected text permanently once saved, but does **not** automatically scrub all XMP metadata, revision history, or structural objects; always run a post-save check.
- **Adobe Acrobat Pro (`Redact` + `Remove Hidden Information`)**: Effective when both steps are run carefully, though expensive and subscription-bound.
- **Print-to-Image → Rebuild PDF (offline)**: Flattens pages safely, though slow and easy to forget metadata on the rebuilt PDF.
- **Browser-local true-destroy tools**: Zero-upload client-side rasterization + clean container rebuild + automated post-export verification.

---

## No-CLI Browser-Local Option

If you prefer not to install CLI tools (or need to redact bank statements, payslips, tax forms, or contracts without uploading files to a cloud server), [RedactScrub](https://redactscrub.com/) performs pixel-level rasterization, fresh container rebuilds, metadata scrubbing, and automated post-export `Cmd+A` verification entirely in browser memory (works offline after first load via Service Worker; built on Apache 2.0 `pdfjs-dist` + MIT `pdf-lib`):

- Redact & verify locally: [https://redactscrub.com/](https://redactscrub.com/)
- Metadata-only scrubber: [https://redactscrub.com/remove-pdf-metadata/](https://redactscrub.com/remove-pdf-metadata/)
- Security architecture notes: [https://redactscrub.com/security-architecture/](https://redactscrub.com/security-architecture/)
- Zero-permission offline Chrome extension (quick risk scan & PII checks): [Chrome Web Store](https://chromewebstore.google.com/detail/jphmjellpgbfolanpjkleepmmkfclhbg) · [Open-source code](https://github.com/samxie7752/redactscrub-extension)

---

## Security & Privacy Reminder

- **Never commit real PDFs** containing PII, tax IDs, or client data to any public repository. (This repo's `.gitignore` blocks `*.pdf` by default.)
- Always treat verification scripts as an extra safety net—manually review the final exported PDF before sending.

## License

MIT — see [LICENSE](./LICENSE).
