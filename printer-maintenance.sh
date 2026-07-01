#!/usr/bin/env bash

set -euo pipefail

# Variables
printer_name="EPSON_ET_2760_Series"
pic_dir="/mnt/Misc-Unknown/zz_meme_of_the_week"

# Functions
function info() {
  msg="$1"
  datetime="$(date +"%Y-%m-%d %H:%M:%S.%3N %Z")"
  light_blue="\033[38;2;91;91;255m"
  white="\033[0m"
  echo -e "[$datetime] [${light_blue}INFO${white}]  $msg"
}

# Find the newest file (glob, not ls-parsing - handles spaces/odd filenames safely)
pic_files=("$pic_dir"/*)
newest_file_path=""
newest_mtime=0
for f in "${pic_files[@]}"; do
  [[ -f "$f" ]] || continue
  mtime="$(stat -c %Y "$f")"
  if (( mtime > newest_mtime )); then
    newest_mtime="$mtime"
    newest_file_path="$f"
  fi
done
if [[ -z "$newest_file_path" ]]; then
  info "No files found in ${pic_dir}. Nothing to print."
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
lp -d "$printer_name" "$printable_path"
info "Successfully printed: ${newest_file_path}"
