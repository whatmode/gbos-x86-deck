#!/bin/sh
# Steam Deck LCD identification helpers; safe to source.
# DMI fields can be overridden for test fixtures.
GBSD_DMI_DIR=${GBSD_DMI_DIR:-/sys/class/dmi/id}

gbos_is_steamdeck_lcd() {
  [ -d "$GBSD_DMI_DIR" ] || return 1
  _gb_vendor=$(cat "$GBSD_DMI_DIR/sys_vendor" 2>/dev/null | tr '[:upper:]' '[:lower:]')
  _gb_product=$(cat "$GBSD_DMI_DIR/product_name" 2>/dev/null | tr '[:upper:]' '[:lower:]')
  _gb_version=$(cat "$GBSD_DMI_DIR/product_version" 2>/dev/null | tr '[:upper:]' '[:lower:]')
  case "$_gb_vendor:$_gb_product:$_gb_version" in
    *:steam deck:*|*:jupiter:*|*:steam deck:*)
      # Reject explicit OLED / Galileo identification.
      case "$_gb_product:$_gb_version" in *oled*|*galileo*) return 1;; esac
      return 0 ;;
  esac
  return 1
}

gbos_steamdeck_lcd_report() {
  if gbos_is_steamdeck_lcd; then
    echo "Steam Deck LCD (DMI match; hardware features not yet validated)"
    return 0
  fi
  echo "Not identified as Steam Deck LCD"
  return 1
}

if [ "${1:-}" = "--check" ]; then
  gbos_steamdeck_lcd_report
fi
