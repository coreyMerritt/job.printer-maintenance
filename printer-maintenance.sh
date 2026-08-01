#!/usr/bin/env bash

set -euo pipefail

# Validation
[[ -n "$PRINTER_ADDRESS" ]]
[[ -n "$PRINTER_NAME" ]]
[[ -d "$BITMAP_IMAGE_DIRECTORY" ]]
[[ -d "$COMPLETED_BITMAP_IMAGE_DIRECTORY" ]]
[[ -d "$ERRORED_BITMAP_IMAGE_DIRECTORY" ]]

# Functions
function info() {
  msg="$1"
  datetime="$(date +"%Y-%m-%d %H:%M:%S.%3N %Z")"
  light_blue="\033[38;2;91;91;255m"
  white="\033[0m"
  echo -e "[$datetime]  [${light_blue}INFO${white}]  $msg"
}

function error() {
  msg="$1"
  datetime="$(date +"%Y-%m-%d %H:%M:%S.%3N %Z")"
  red="\033[38;2;255;0;0m"
  white="\033[0m"
  echo -e "[$datetime] [${red}ERROR${white}]  $msg" >&2
}

function getNewestFilepathInDir() {
  dir="$1"
  bitmap_image_files=("$dir"/*)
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
  echo "$newest_file_path"
}

function convertBitmapImage() {
  printable_path="/tmp/printer-meme-$(date +%s)-$$.jpg"
  info "Converting to a printable format: ${newest_file_path} -> ${printable_path}"
  if command -v magick >/dev/null 2>&1; then
    magick "$newest_file_path" -colorspace sRGB -interlace none "$printable_path"
  else
    convert "$newest_file_path" -colorspace sRGB -interlace none "$printable_path"
  fi
}

# Ensure root is recognized as a CUPS system/admin user
echo "SystemGroup root" >> /etc/cups/cups-files.conf

# Start a local CUPS scheduler
info "Starting local CUPS scheduler..."
mkdir -p /run/cups /var/log/cups /var/spool/cups/tmp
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

timeout=120
while true; do
  newest_file_path="$(getNewestFilepathInDir "$BITMAP_IMAGE_DIRECTORY")"
  if [[ -z "$newest_file_path" ]]; then
    info "No files found in ${BITMAP_IMAGE_DIRECTORY}. Nothing to print."
    exit 0
  fi
  convertBitmapImage "$newest_file_path"
  trap 'rm -f "$printable_path"' EXIT
  info "Attempting to print: ${newest_file_path}"
  lp -d "$PRINTER_NAME" "$printable_path"
  start_time="$(date +%s)"
  succeeded=true
  while lpstat -o "$PRINTER_NAME" >/dev/null 2>&1 && [[ -n "$(lpstat -o "$PRINTER_NAME")" ]]; do
    current_time="$(date +%s)"
    if (( current_time - start_time > timeout )); then
      succeeded=false
      break
    fi
    info "Waiting for print job to complete..."
    sleep 1
  done
  rm -f "$printable_path"
  if [[ "$succeeded" == true ]]; then
    info "Successfully printed: ${newest_file_path}"
    mv "$newest_file_path" "${COMPLETED_BITMAP_IMAGE_DIRECTORY}/"
    break
  else
    error "Timed out printing: ${newest_file_path}"
    cancel -a "$PRINTER_NAME" || true
    cupsenable "$PRINTER_NAME" || true
    mv "$newest_file_path" "${ERRORED_BITMAP_IMAGE_DIRECTORY}/"
  fi
done