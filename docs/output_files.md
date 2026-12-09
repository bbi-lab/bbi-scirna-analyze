## Output files

All paths are relative to `<output_dir>`. In file names, `<s>` is the
`<sample>-<NNN>` prefix, for example `SeahubZ01-001`. The pipeline copies
these files out of the work directory, so they remain after
`work_analyze/` is deleted.

### Alignment and STARsolo statistics

| File | Format | Contents | Process | Written when |
|---|---|---|---|---|
| `<s>.aligned.bam` | BAM | Merged STARsolo alignments for the sample | merge_align | always |
| `<s>.starsolo.cell_reads.stats` | TSV, header | Per-barcode STARsolo read statistics (`CB`, `cbMatch`, `exonic`, `intronic`, `mito`, `nUMIunique`, `nGenesUnique`, ...): the `CellReads.stats` files from all alignment chunks, concatenated. Each chunk's `CBnotInPasslist` row is kept and given a `.fileN` suffix. | merge_starsolo_reports | always |
| `<s>_Features.stats` | text, two columns | STARsolo feature-assignment counts (`noUnmapped`, `noNoFeature`, `MultiFeature`, ...) | merge_starsolo_reports | always |
| `<s>_Summary.txt` | text | STARsolo run summary (number of reads, valid barcodes, sequencing saturation, ...) | merge_starsolo_reports | always |
| `<s>_counts_per_cell.txt` | TSV, header | Per-cell counts: `cell`, `cbMatch`, `nUMIunique`, `nUMImulti`, `nUMItot`, `exonic`, `intronic`, `mito` | split_starsolo_stats | always |
| `trim_galore/<s>_<NNN>_<NNN>.trimming_report.txt` | text | trim_galore report, one per input BAM chunk | trim_bams | Illumina only |
| `<s>_trimgalore_counts.json` | JSON | Read counts from the trim_galore logs, combined across chunks | aggregate_trimmer_logs | Illumina only |

### Count matrix and cell data

| File | Format | Contents | Process | Written when |
|---|---|---|---|---|
| `<s>_counts.raw.matrix.mtx` | Matrix Market (real) | Gene-by-cell UMI count matrix | cat_matrices_raw | always |
| `<s>_counts.raw.cells.tsv` | TSV, no header | Cell barcodes, one per matrix column | cat_matrices_raw | always |
| `<s>_counts.raw.features.tsv` | TSV, no header | Gene ID, gene name and feature type, one per matrix row | cat_matrices_raw | always |
| `<s>_umi_counts.tsv` | TSV, no header | Per cell: barcode, non-mitochondrial UMIs, mitochondrial UMIs | make_umi_counts | always |
| `<s>_emptyDrops.RDS` | R RDS | emptyDrops results | run_empty_drops | `run_empty_drops = true` |
| `<s>_run_emptyDrops.log` | text | emptyDrops status message | run_empty_drops | `run_empty_drops = true` |
| `<s>_umap.raw.png` | PNG | UMAP of the raw CDS | make_cds_raw | always |
| `<s>_scrublet_out.csv` | CSV, no header | Per cell: scrublet doublet score, predicted-doublet flag (0/1) | run_scrublet | `run_scrublet = true` |
| `run_scrublet.log` | text | scrublet progress log | run_scrublet | `run_scrublet = true` |
| `<s>_cds.raw.mobs/` | monocle3 saved CDS directory | Raw cell_data_set (`cds_object.rds`, BPCells matrix, UMAP model) | run_scrublet | always |
| `<s>_cds.raw.col_data.tsv` | TSV, header | colData of the raw CDS (see "CDS colData columns" in `manual.md`) | run_scrublet | always |

### Hashing

| File | Format | Contents | Process | Written when |
|---|---|---|---|---|
| `<s>_hash_hashseq_map.tsv` | TSV, header | `hash_name`, `hash_name_edited`, `oligo_sequence` | process_hashes | hashed samples |
| `<s>.hashumis.mtx` | Matrix Market (integer) | Hash-by-cell hash UMI matrix | cat_hashes | hashed samples |
| `<s>.hashumis_hashes.txt` | text | Hash names (edited), one per matrix row | cat_hashes | hashed samples |
| `<s>.hashumis_cells.txt` | text | Cell barcodes, one per matrix column | cat_hashes | hashed samples |
| `<s>_hash_assigned_table.txt` | TSV, no header | Sample, cell, hash name, UMI count | cat_hashes | hashed samples |
| `<s>_hash_umis_per_cell.txt` | TSV, no header | Sample, cell, hash UMIs | cat_hashes | hashed samples |
| `<s>_hash_reads_per_cell.txt` | TSV, no header | Sample, cell, hash reads | cat_hashes | hashed samples |
| `<s>_hash_dup_per_cell.txt` | TSV, no header | Sample, cell, hash UMIs, hash reads, duplication % | cat_hashes | hashed samples |
| `<s>_hash_read_rate.txt` | text | Total reads, hash reads, hash rate | cat_hashes | hashed samples |
| `<s>_hash.log` | text | process_hashes log (UMIs found with 0 or 1 corrections, read counts), one block per chunk | cat_hashes | hashed samples |
| `<s>_hash_knee_plot.png` | PNG | Knee plot of hash UMIs per cell | hash_umi_knee_plot | hashed samples |
| `<s>_total_hash_dup_rate.csv` | CSV | Hash duplication rate, grouped by `hash_dup` | calc_tot_hash_dup | hashed samples, `hash_dup` set |
| `<s>_hash_table.raw.csv` | CSV, header | Per cell: `hash_umis`, `pval`, `qval`, `top_to_second_best_ratio`, `top_oligo`, `top_oligo_seq`, `best_hash_umi`, `second_best_hash_umi` | assign_hash_raw | hashed samples |
| `<s>_hash_cds.raw.mobs/` | monocle3 saved CDS directory | Raw CDS with the hash columns added to colData | assign_hash_raw | hashed samples |
| `<s>_hash_cds.raw.col_data.tsv` | TSV, header | colData of the hash CDS | assign_hash_raw | hashed samples |

### QC

| File | Format | Contents | Process | Written when |
|---|---|---|---|---|
| `<s>_knee_plot.png` | PNG | UMIs-per-cell knee plot with the UMI cutoff | make_generate_qc_* | always |
| `<s>_umi_cutoff.txt` | text | UMI cutoff used for QC (a single number) | make_generate_qc_* | always |
| `<s>_umi.png` | PNG | UMI and mitochondrial QC plots | make_generate_qc_* | always |
| `<s>_genes_by_umi.png` | PNG | Genes detected vs. UMIs per cell | make_generate_qc_* | always |
| `<s>_pseudobulk_heatmap.png` | PNG | Pseudobulk correlation heatmap across barcodes | make_generate_qc_* | always |
| `<s>_pseudobulk_histogram.png` | PNG | Distribution of the pseudobulk correlations | make_generate_qc_* | always |
| `<s>_RT_barcode_pseudobulk_correlations.txt` | TSV, header | Pearson correlations between RT barcodes | make_generate_qc_* | always |
| `<s>_Ligation_plate_pseudobulk_correlations.txt` | TSV, header | Pearson correlations between ligation plates | make_generate_qc_* | always |
| `<s>_P5_barcode_pseudobulk_correlations.txt` | TSV, header | Pearson correlations between P5 barcodes | make_generate_qc_* | always |
| `<s>_hash_plots.png` | PNG | Hash QC plots | make_generate_qc_hash | hashed samples |
| `<s>_no_collision.txt` | TSV | Barnyard collision rate (`NA` when not a barnyard experiment) | make_generate_qc_* | always |

### Top-level directories

| Path | Contents | Process |
|---|---|---|
| `json_files/*.json` | Work lists: `sample_map`, `merge_demux`, `trim_bam` (Illumina), `merge_hash_reads` (Ultima), `process_hashes`, `star_align`, `merge_align`, `umi_counts` | make_*_json |
| `raw_log/<process>/<index>/version.json` | Provenance (program versions and command line) for every task | all processes |
| `exp_dash/` | Experiment dashboard | make_experiment_dashboard |
