#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
FIXTURES="$ROOT/Tests/Fixtures"

for source in "$FIXTURES"/*Course(/); do
  name="${source:t}"
  archive="$FIXTURES/${name}.zip"
  rm -f "$archive"
  (
    cd "$source"
    /usr/bin/zip -q -r "$archive" .
  )
  echo "Built ${archive#$ROOT/}"
done
