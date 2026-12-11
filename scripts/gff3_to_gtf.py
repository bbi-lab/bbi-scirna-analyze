#!/usr/bin/env python3
"""Convert a GFF3 file to GTF.

The feature hierarchy is inferred from Parent links rather than from type names:
  * top-level features (no Parent) are genes; region-like types
    (chromosome, scaffold, biological_region, ...) are skipped
  * features whose parent is a gene are transcripts (mRNA, tRNA, lnc_RNA, ...)
  * features below a transcript (exon, CDS, UTRs, ...) are sub-features

Every output line carries gene_id; every non-gene line carries transcript_id.
Sub-features with several parents (Parent=a,b) are written once per transcript.
gene_name / gene_biotype (from Name / biotype on the gene) are copied to all
of the gene's lines; transcript_name / transcript_biotype likewise for the
transcript's lines.

Claude opus 5.5 generated this script.
"""
import argparse
import gzip
import sys
import urllib.parse
from collections import Counter

# Top-level types that are not genes.
SKIP_TYPES = {'chromosome', 'scaffold', 'contig', 'supercontig', 'region',
              'biological_region'}

# Types that are always sub-features, even when attached directly to a gene.
SUBFEATURE_TYPES = {'exon', 'CDS', 'five_prime_UTR', 'three_prime_UTR', 'UTR',
                    'start_codon', 'stop_codon', 'intron'}

# GFF3 type -> GTF type for sub-features. Unlisted types are kept as-is.
SUBFEATURE_TYPE_MAP = {'five_prime_UTR': 'five_prime_utr',
                       'three_prime_UTR': 'three_prime_utr'}

# Attributes that are consumed or recomputed, so are not copied verbatim.
RESERVED_ATTRS = {'ID', 'Parent', 'Name', 'biotype',
                  'gene_id', 'transcript_id', 'gene_name', 'gene_biotype',
                  'transcript_name', 'transcript_biotype'}

ID_PREFIXES = ('gene:', 'transcript:')


def open_text(path, mode):
    if path.endswith('.gz'):
        return gzip.open(path, mode + 't')
    return open(path, mode)


def iter_records(path, warn=True):
    """Yields the 9 columns of each feature line; stops at a ##FASTA section."""
    with open_text(path, 'r') as f:
        for lineno, line in enumerate(f, 1):
            if line.startswith('##FASTA'):
                return
            if line.startswith('#') or not line.strip():
                continue
            cols = line.rstrip('\r\n').split('\t')
            if len(cols) != 9:
                if warn:
                    sys.stderr.write(f'warning: line {lineno}: expected 9 '
                                     f'columns, found {len(cols)}; skipped\n')
                continue
            yield cols


def parse_gff3_attributes(attr_string):
    """Parses GFF3 attributes into a dict of key -> list of decoded values.

    Values are split on literal commas before percent-decoding, so encoded
    commas (%2C) inside a value are preserved.
    """
    attrs = {}
    for pair in attr_string.split(';'):
        pair = pair.strip()
        if not pair or '=' not in pair:
            continue
        key, value = pair.split('=', 1)
        attrs[key] = [urllib.parse.unquote(v) for v in value.split(',')]
    return attrs


def gtf_escape(value):
    """Re-encodes characters that would break a GTF attribute column."""
    return (value.replace(';', '%3B').replace('"', '%22')
                 .replace('\t', '%09').replace('\n', '%0A').replace('\r', '%0D'))


def format_gtf_attributes(attrs):
    """Formats an ordered dict as GTF attributes; gene_id/transcript_id go first."""
    return ' '.join(f'{k} "{gtf_escape(v)}";' for k, v in attrs.items())


def convert_gff3_to_gtf(input_path, output_path, strip_prefixes=False):
    stats = Counter()

    # Pass 1: record type, parents and attributes of every feature with an ID.
    features = {}
    for cols in iter_records(input_path):
        attrs = parse_gff3_attributes(cols[8])
        ids = attrs.get('ID')
        if ids and ids[0] not in features:  # CDS lines may share one ID
            features[ids[0]] = {'type': cols[2],
                                'parents': attrs.get('Parent', []),
                                'attrs': attrs}

    def clean_id(fid):
        if strip_prefixes:
            for prefix in ID_PREFIXES:
                if fid.startswith(prefix):
                    return fid[len(prefix):]
        return fid

    def classify(ftype, parents):
        """Returns 'skip', 'gene', 'transcript' or 'sub'."""
        if not parents:
            return 'skip' if ftype in SKIP_TYPES else 'gene'
        if ftype in SUBFEATURE_TYPES:
            return 'sub'
        return 'transcript' if level_of(parents[0]) == 'gene' else 'sub'

    levels = {}
    undefined_parents = set()

    def level_of(fid):
        if fid in levels:
            if levels[fid] is None:
                raise ValueError(f'cycle in Parent links at {fid}')
            return levels[fid]
        f = features.get(fid)
        if f is None:
            # Parent referenced but never defined: treat as a gene.
            undefined_parents.add(fid)
            levels[fid] = 'gene'
        else:
            levels[fid] = None  # in progress, for cycle detection
            levels[fid] = classify(f['type'], f['parents'])
        return levels[fid]

    def walk_up(fid, stop):
        """Follows first parents from fid until stop(id) is true."""
        seen = set()
        while not stop(fid):
            if fid in seen:
                raise ValueError(f'cycle in Parent links at {fid}')
            seen.add(fid)
            fid = features[fid]['parents'][0]
        return fid

    def gene_of(fid):
        return walk_up(fid, lambda x: level_of(x) == 'gene')

    def transcript_of(fid):
        """Nearest transcript at or above fid, or None if it hangs off a gene."""
        t = walk_up(fid, lambda x: level_of(x) in ('gene', 'transcript'))
        return t if level_of(t) == 'transcript' else None

    def first(attrs, *keys):
        for k in keys:
            if k in attrs:
                return ','.join(attrs[k])
        return None

    def gene_info(gid):
        a = features[gid]['attrs'] if gid in features else {}
        return {'gene_name': first(a, 'Name', 'gene_name'),
                'gene_biotype': first(a, 'biotype', 'gene_biotype', 'gene_type')}

    def transcript_info(tid):
        a = features[tid]['attrs'] if tid in features else {}
        return {'transcript_name': first(a, 'Name', 'transcript_name'),
                'transcript_biotype': first(a, 'biotype', 'transcript_biotype',
                                            'transcript_type')}

    def build(gid, tid, extra, attrs):
        out = {'gene_id': clean_id(gid)}
        if tid is not None:
            out['transcript_id'] = clean_id(tid)
        for k, v in extra.items():
            if v is not None:
                out[k] = v
        for k, v in attrs.items():
            if k not in RESERVED_ATTRS:
                out[k] = ','.join(v)
        return out

    # Pass 2: write GTF lines.
    with open_text(output_path, 'w') as fout:
        def emit(cols, gtf_type, attrs):
            fout.write('\t'.join(cols[:2] + [gtf_type] + cols[3:8]
                                 + [format_gtf_attributes(attrs)]) + '\n')
            stats[f'written {gtf_type}'] += 1

        for cols in iter_records(input_path, warn=False):
            ftype = cols[2]
            attrs = parse_gff3_attributes(cols[8])
            parents = attrs.get('Parent', [])
            fid = attrs['ID'][0] if 'ID' in attrs else None
            level = classify(ftype, parents)

            if level == 'skip':
                stats[f'skipped {ftype}'] += 1
                continue

            if level in ('gene', 'transcript') and fid is None:
                stats[f'skipped {level}-level {ftype} without ID'] += 1
                continue

            if level == 'gene':
                emit(cols, 'gene', build(fid, None, gene_info(fid), attrs))

            elif level == 'transcript':
                gid = gene_of(fid)
                extra = {**gene_info(gid), **transcript_info(fid)}
                emit(cols, 'transcript', build(gid, fid, extra, attrs))

            else:  # sub-feature: one line per distinct transcript parent
                gtf_type = SUBFEATURE_TYPE_MAP.get(ftype, ftype)
                done = set()
                for p in parents:
                    tid = transcript_of(p)
                    gid = gene_of(p)
                    if tid is None:
                        # Hangs directly off a gene: use the gene as transcript.
                        stats[f'{ftype} attached directly to a gene'] += 1
                        tid = gid
                    if tid in done:
                        continue
                    done.add(tid)
                    extra = {**gene_info(gid), **transcript_info(tid)}
                    emit(cols, gtf_type, build(gid, tid, extra, attrs))

    if undefined_parents:
        stats['undefined Parent IDs (treated as genes)'] = len(undefined_parents)
    for k in sorted(stats):
        sys.stderr.write(f'{k}: {stats[k]}\n')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('input', help='input GFF3 (optionally .gz)')
    parser.add_argument('output', help='output GTF (optionally .gz)')
    parser.add_argument('--strip-prefixes', action='store_true',
                        help='remove Ensembl "gene:" / "transcript:" prefixes '
                             'from gene_id and transcript_id')
    args = parser.parse_args()
    convert_gff3_to_gtf(args.input, args.output, args.strip_prefixes)
