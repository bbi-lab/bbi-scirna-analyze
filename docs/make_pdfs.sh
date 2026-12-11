#!/bin/bash
#
# Make docs/manual.pdf and docs/output_files.pdf from the Markdown files in docs/.
#
# Usage: docs/make_pdfs.sh    (it can be run from any directory)
#
# Needs pandoc and XeLaTeX with the fvextra, xurl, etoolbox and needspace packages.
#
# Notes:
#   o  The title, subtitle and date are set here, not in the Markdown files.
#      The date is today's date.
#   o  The output_files.md tables are wide, so this script sets their column
#      widths. It does that in a temporary copy of output_files.md by replacing
#      table separator lines of the form '|---|---|---|---|---|' (5 columns) and
#      '|---|---|---|' (3 columns) with lines whose dash counts give the
#      relative widths. output_files.md itself is not changed. Keep the
#      separator lines in that form, or the columns come out evenly spaced.
#

set -euo pipefail

PANDOC=${PANDOC:-pandoc}

DOCS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT

TITLE='bbi-scirna-analyze'
DATE=$(date +%F)

#
# LaTeX header for both documents: wrap long code lines and URLs, and
# use a smaller font and more row spacing in tables.
#
cat > "$TMP_DIR/header_common.tex" <<'EOF'
\usepackage{fvextra}
\DefineVerbatimEnvironment{Highlighting}{Verbatim}{breaklines,breakanywhere,commandchars=\\\{\}}
\usepackage{xurl}
\usepackage{etoolbox}
\AtBeginEnvironment{longtable}{\small}
\renewcommand{\arraystretch}{1.2}
EOF

#
# Extra header for output_files: allow line breaks after underscores in long
# file and process names, use an even smaller table font, and keep each
# subsection heading on the same page as its table.
#
cp "$TMP_DIR/header_common.tex" "$TMP_DIR/header_tables.tex"
cat >> "$TMP_DIR/header_tables.tex" <<'EOF'
\let\oldunderscore\_
\renewcommand{\_}{\oldunderscore\allowbreak}
\AtBeginEnvironment{longtable}{\footnotesize}
\usepackage{needspace}
\pretocmd{\subsubsection}{\needspace{8\baselineskip}}{}{}
EOF

#
# Manual: portrait, with a table of contents and numbered sections.
#
"$PANDOC" "$DOCS_DIR/manual.md" -o "$DOCS_DIR/manual.pdf" \
  --pdf-engine=xelatex --toc --number-sections \
  -M title="$TITLE" -M subtitle='Pipeline documentation' -M date="$DATE" \
  -V geometry:margin=1in -V colorlinks -V fontsize=10pt \
  --highlight-style=tango -H "$TMP_DIR/header_common.tex"
echo "Wrote $DOCS_DIR/manual.pdf"

#
# Output file reference: landscape, with set table column widths.
#   5-column tables: File, Format, Contents, Process, Written when
#   3-column table:  Path, Contents, Process
#
sed -e 's/^|---|---|---|---|---|$/|--------------------------|---------|---------------------------|------------------|---------|/' \
    -e 's/^|---|---|---|$/|-------------------------|-----------------------------------|-----------|/' \
    "$DOCS_DIR/output_files.md" > "$TMP_DIR/output_files.md"

"$PANDOC" "$TMP_DIR/output_files.md" -o "$DOCS_DIR/output_files.pdf" \
  --pdf-engine=xelatex --columns=40 \
  -M title="$TITLE" -M subtitle='Output file reference' -M date="$DATE" \
  -V geometry:landscape,margin=0.7in -V colorlinks -V fontsize=10pt \
  -H "$TMP_DIR/header_tables.tex"
echo "Wrote $DOCS_DIR/output_files.pdf"
