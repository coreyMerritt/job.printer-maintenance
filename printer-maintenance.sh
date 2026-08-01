#!/usr/bin/env bash

set -euo pipefail

# Validate vars
[[ -n "$PRINTER_ADDRESS" ]]
[[ -n "$PRINTER_NAME" ]]
[[ -d "$BITMAP_IMAGE_DIRECTORY" ]]
[[ -d "$COMPLETED_BITMAP_IMAGE_DIRECTORY" ]]

# Functions
function info() {
  msg="$1"
  datetime="$(date +"%Y-%m-%d %H:%M:%S.%3N %Z")"
  light_blue="\033[38;2;91;91;255m"
  white="\033[0m"
  echo -e "[$datetime] [${light_blue}INFO${white}]  $msg"
}

# Ensure root is recognized as a CUPS system/admin user
echo "SystemGroup root" >> /etc/cups/cups-files.conf

# Start a local CUPS scheduler
info "Starting local CUPS scheduler..."
mkdir -p /run/cups /var/log/cups /var/spool/cups/tmp
echo "SystemGroup root" >> /etc/cups/cups-files.conf
/usr/sbin/cupsd
sleep 2  # give cupsd a moment to come up before we talk to it

# Register the printer
if ! lpstat -p "$PRINTER_NAME" >/dev/null 2>&1; then
  info "Registering printer ${PRINTER_NAME} at ${PRINTER_ADDRESS}..."
  lpadmin \
    -p "$PRINTER_NAME" \
    -E \
    -v "ipps://${PRINTER_ADDRESS}:631/ipp/print" \
    -P "./EPSON_ET_2760_Series.ppd"
    
fi

# Find the newest file (glob, not ls-parsing - handles spaces/odd filenames safely)
bitmap_image_files=("$BITMAP_IMAGE_DIRECTORY"/*)
newest_file_path=""
newest_mtime=0
for f in "${bitmap_image_files[@]}"; do
  [[ -f "$f" ]] || continue
  mtime="$(stat -c %Y "$f")"
  if (( mtime > newest_mtime )); then
    newest_mtime="$mtime"
    newest_file_path="$f"
  fi
done
if [[ -z "$newest_file_path" ]]; then
  info "No files found in ${BITMAP_IMAGE_DIRECTORY}. Nothing to print."
  exit 1
fi

# Convert the image into a consistant/printable format
printable_path="/tmp/printer-meme-$(date +%s)-$$.jpg"
trap 'rm -f "$printable_path"' EXIT
info "Converting to a printable format: ${newest_file_path} -> ${printable_path}"
if command -v magick >/dev/null 2>&1; then
  magick "$newest_file_path" -colorspace sRGB -interlace none "$printable_path"
else
  convert "$newest_file_path" -colorspace sRGB -interlace none "$printable_path"
fi

# Print
info "Attempting to queue job on the printer..."
lp -d "$PRINTER_NAME" "$printable_path"
while lpstat -o "$PRINTER_NAME" >/dev/null 2>&1 && [[ -n "$(lpstat -o "$PRINTER_NAME")" ]]; do
  info "Waiting for print job to complete..."
  sleep 1
done
info "Successfully printed: ${newest_file_path}"

# Move the bitmap image into a directory so that it isn't printed again
mv "$newest_file_path" "${COMPLETED_BITMAP_IMAGE_DIRECTORY}/"