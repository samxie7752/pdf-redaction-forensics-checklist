#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <file.pdf> [forbidden-term-1 ...]"
  echo "Example: $0 redacted.pdf \"123-45-6789\" \"DE89 3704\""
  exit 2
fi

FILE="$1"
shift
TERMS=("$@")

if [[ ! -f "$FILE" ]]; then
  echo "Error: file not found: $FILE" >&2
  exit 2
fi

ISSUES=0

echo "==> PDF Redaction Forensics Check (read-only, 100% local)"
echo "    File: $FILE"
echo ""

# 1. Incremental revision count (%%EOF)
EOF_COUNT=$(grep -ao '%%EOF' "$FILE" | wc -l | tr -d ' ')
if [[ "$EOF_COUNT" -gt 1 ]]; then
  echo "[FAIL] Incremental revisions (%%EOF count): $EOF_COUNT (expected 1)"
  ISSUES=$((ISSUES + 1))
else
  echo "[PASS] Incremental revisions (%%EOF count): $EOF_COUNT"
fi

# 2. Raw structural marker scan
echo ""
echo "==> Structural marker scan"
MARKERS=(
  "/Metadata"
  "/Annots"
  "/AcroForm"
  "/Outlines"
  "/Thumb"
  "/EmbeddedFiles"
  "/JavaScript"
  "/AA"
  "/OCProperties"
  "/PieceInfo"
)
MARKER_HITS=0
for marker in "${MARKERS[@]}"; do
  count=$(grep -aoF "$marker" "$FILE" | wc -l | tr -d ' ' || true)
  if [[ "$count" -gt 0 ]]; then
    echo "[WARN] Found $marker ($count occurrence(s))"
    MARKER_HITS=$((MARKER_HITS + 1))
    ISSUES=$((ISSUES + 1))
  fi
done
if [[ "$MARKER_HITS" -eq 0 ]]; then
  echo "[PASS] No flagged hidden-structure markers found in raw bytes"
fi

# 3. Extractable text leak check via pdftotext (Poppler)
echo ""
echo "==> Extractable text check (pdftotext)"
if command -v pdftotext >/dev/null 2>&1; then
  EXTRACTED="$(mktemp)"
  trap 'rm -f "$EXTRACTED"' EXIT
  if pdftotext "$FILE" "$EXTRACTED" 2>/dev/null; then
    if [[ ${#TERMS[@]} -eq 0 ]]; then
      CHAR_COUNT=$(wc -c < "$EXTRACTED" | tr -d ' ')
      echo "[INFO] No forbidden terms supplied. Total extracted bytes: $CHAR_COUNT"
    else
      LEAK_COUNT=0
      for term in "${TERMS[@]}"; do
        if grep -Fqi -- "$term" "$EXTRACTED"; then
          LEAK_COUNT=$((LEAK_COUNT + 1))
          ISSUES=$((ISSUES + 1))
          echo "[FAIL] Forbidden term detected in extracted text layer (index #$LEAK_COUNT — value suppressed)"
        fi
      done
      if [[ "$LEAK_COUNT" -eq 0 ]]; then
        echo "[PASS] 0 of ${#TERMS[@]} forbidden term(s) found in extracted text"
      fi
    fi
  else
    echo "[WARN] pdftotext could not parse this PDF (possibly encrypted or malformed)"
  fi
else
  echo "[SKIP] pdftotext not installed (brew install poppler / apt install poppler-utils)"
fi

# 4. Metadata inspection via exiftool
echo ""
echo "==> Metadata inspection (exiftool)"
if command -v exiftool >/dev/null 2>&1; then
  META_OUT=$(exiftool -s -Title -Author -Subject -Keywords -Creator -Producer -CreateDate -ModifyDate -XMP "$FILE" 2>/dev/null || true)
  if [[ -n "$META_OUT" ]]; then
    echo "[WARN] Non-empty metadata fields detected:"
    echo "$META_OUT"
    ISSUES=$((ISSUES + 1))
  else
    echo "[PASS] Core Info/XMP metadata fields appear empty"
  fi
else
  echo "[SKIP] exiftool not installed (brew install exiftool / apt install libimage-exiftool-perl)"
fi

# 5. Structural integrity via qpdf
echo ""
echo "==> Structural check (qpdf)"
if command -v qpdf >/dev/null 2>&1; then
  if qpdf --check "$FILE" >/dev/null 2>&1; then
    echo "[PASS] qpdf --check passed"
  else
    echo "[WARN] qpdf --check reported warnings or errors (run 'qpdf --check \"$FILE\"' to inspect)"
  fi
else
  echo "[SKIP] qpdf not installed (brew install qpdf / apt install qpdf)"
fi

echo ""
if [[ "$ISSUES" -gt 0 ]]; then
  echo "RESULT: $ISSUES potential leak/risk indicator(s) found. Do NOT share until resolved."
  exit 1
else
  echo "RESULT: Clean across all executed checks. (Always perform a visual + manual Cmd+A review too.)"
  exit 0
fi
