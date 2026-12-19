#!/bin/sh
# Copies books to the iPad's 451 inbox over USB; the app imports them the next time it opens.
# Usage: ./push-book.sh book.epub [more.epub other.pdf ...]
set -e
[ $# -gt 0 ] || { echo "usage: $0 book.epub|book.pdf ..." >&2; exit 1; }
afcclient mkdir /451/Inbox >/dev/null 2>&1 || true
for book in "$@"; do
    case "$book" in
    *.epub | *.pdf) ;;
    *) echo "skipping $book: not an .epub or .pdf" >&2; continue ;;
    esac
    afcclient put "$book" "/451/Inbox/$(basename "$book")"
    echo "sent $(basename "$book")"
done
echo "Open 451 on the iPad (or switch back to it) to add them."
