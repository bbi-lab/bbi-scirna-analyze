#!/usr/bin/env python3
"""Make a gene TSV from a GTF file (Python port of make_genes_tsv.sh).

For each 'gene' line in the GTF, writes one tab-separated row:

    chromosome  start  end  gene_id  255  strand

Rows are sorted by chromosome (byte order) then start (numeric), matching
`LC_ALL=C sort -k1,1 -k2,2n`. The TSV is used by make_cds.R in the
bbi-lab/bbi-scirna-analyze pipeline.

Claude opus 5.5 generated this script.
"""
import argparse
import gzip
import sys


def open_text(path, mode):
    if path.endswith('.gz'):
        return gzip.open(path, mode + 't')
    return open(path, mode)


def parse_gene_id(attr_string):
    """Returns the gene_id value from a GTF attribute column, or ''.

    Mirrors the awk logic: split on ';', then on whitespace; take the token
    after 'gene_id' and remove double quotes. If gene_id occurs more than
    once, the last occurrence wins.
    """
    gene_id = ''
    for field in attr_string.split(';'):
        tokens = field.split()
        if tokens and tokens[0] == 'gene_id':
            gene_id = tokens[1] if len(tokens) > 1 else ''
    return gene_id.replace('"', '')


def make_genes_tsv(gtf_in, tsv_out):
    rows = []
    missing_id = 0
    with open_text(gtf_in, 'r') as f:
        for line in f:
            if line.startswith('#'):
                continue
            cols = line.rstrip('\r\n').split('\t')
            if len(cols) < 9 or cols[2] != 'gene':
                continue
            gene_id = parse_gene_id(cols[8])
            if not gene_id:
                missing_id += 1
            rows.append((cols[0], cols[3], cols[4], gene_id, '255', cols[6]))

    # Equivalent of `LC_ALL=C sort -k1,1 -k2,2n`: chromosome by byte order,
    # start numerically; ties fall back to comparing the whole line, as sort does.
    rows.sort(key=lambda r: (r[0].encode(), int(r[1]), '\t'.join(r).encode()))

    with open_text(tsv_out, 'w') as out:
        for r in rows:
            out.write('\t'.join(r) + '\n')

    sys.stderr.write(f'wrote {len(rows)} genes to {tsv_out}\n')
    if missing_id:
        sys.stderr.write(f'warning: {missing_id} gene lines have no gene_id '
                         f'attribute (is the input really a GTF?)\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('gtf_in', help='input GTF (optionally .gz)')
    parser.add_argument('tsv_out', help='output TSV (optionally .gz)')
    args = parser.parse_args()
    make_genes_tsv(args.gtf_in, args.tsv_out)
