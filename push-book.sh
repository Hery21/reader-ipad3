#!/bin/sh
# Copies books to the iPad's 451 inbox over USB; the app imports them the next time it opens.
# Usage: ./push-book.sh [--phone] book.epub [more.epub other.pdf ...]
set -e
# The iPad (the armv7 device) takes books in /451/Inbox. --phone: the iPhone's Documents/Import,
# reachable because the app shares its files (tools/build-phone.sh).
phone=""
[ "$1" = "--phone" ] && { phone=1; shift; }
udid=""
for u in $(idevice_id -l); do
    case "$(ideviceinfo -u "$u" -k CPUArchitecture)" in
    arm64*) [ -n "$phone" ] && udid=$u ;;
    *) [ -z "$phone" ] && udid=$u ;;
    esac
done
[ -n "$udid" ] || { echo "that device is not on USB" >&2; exit 1; }
if [ -n "$phone" ]; then
    app=$(ideviceinstaller -u "$udid" list --user | grep -o '^[^,]*dev\.hery21\.vidya' | head -1)
    afc() { afcclient -u "$udid" --documents "$app" "$@"; }
    inbox=/Documents/Import where="the iPhone"
else
    afc() { afcclient -u "$udid" "$@"; }
    inbox=/451/Inbox where="the iPad"
fi
[ $# -gt 0 ] || { echo "usage: $0 book.epub|book.pdf ..." >&2; exit 1; }
afc mkdir $inbox >/dev/null 2>&1 || true
for book in "$@"; do
    case "$book" in
    *.epub | *.pdf) ;;
    *) echo "skipping $book: not an .epub or .pdf" >&2; continue ;;
    esac
    afc put "$book" "$inbox/$(basename "$book")"
    echo "sent $(basename "$book")"
done
echo "Open Vidya on $where (or switch back to it) to add them."
