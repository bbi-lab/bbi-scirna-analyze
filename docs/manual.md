# Introduction

*bbi-scirna-analyze* is a Nextflow pipeline that processes single-cell
combinatorial-indexing RNA-seq data. It reads the unaligned BAM files written
by the *bbi-scirna-demux* pipeline (Illumina) or the *bbi-scirna-demux-ult*
pipeline (Ultima). It trims and aligns the reads, and it produces:

- Monocle3 CDS objects
- hash assignments
- QC plots
- an experiment dashboard

The current pipeline version is 0.10.0, set by `params.version` in
`nextflow.config`. Use the `main` branch for production runs.

The pipeline sits between demultiplexing and downstream analysis:

```
bbi-scirna-demux / bbi-scirna-demux-ult  ->  bbi-scirna-analyze  ->  downstream analysis
```


# Pipeline overview

## Steps

The workflow in `main.nf` runs the steps below. An arrow (→) joins processes
that run in sequence within one step. Most steps begin with a `make_*_json`
process that writes a JSON work list from the samplesheet.

| Step | Nextflow processes | What it does |
|:--|:----------|:-------------|
| 1 | `make_sample_map_json` | Combines the samplesheet with `bin/genomes_data.json`. |
| 2 | `make_merge_demux_json` → `merge_demux` | Merges the per-lane BAM files with `samtools sort` and `samtools merge`. |
| 2u | `make_merge_hash_reads_json` → `merge_hash_reads` | **Ultima only.** Merges the hash-read TSV files. |
| 3 | `make_process_hashes_json` → `process_hashes` → `cat_hashes` | Finds hash reads and counts hash UMIs per cell, using `process_hashes_illumina` or `process_hashes_ultima`. |
| 4 | `hash_umi_knee_plot`, `calc_tot_hash_dup` | Hash QC. |
| 5 | `make_trim_bam_json` → `trim_bams` → `aggregate_trimmer_logs` | **Illumina only.** Trims reads with `trim_galore_rust`. |
| 6 | `make_star_align_json` → `align_bams` | Aligns reads with STARsolo. |
| 7 | `make_merge_align_json` → `merge_align` | Merges the aligned BAM files with `sambamba merge`. |
| 8 | `merge_starsolo_reports`, `split_starsolo_stats` | Merges the STARsolo reports and extracts counts per cell. |
| 9 | `cat_matrices_raw` | Concatenates the raw count matrices (`UniqueAndMult-PropUnique.mtx`). |
| 10 | `make_umi_counts_json` → `make_umi_counts` | Counts total and mitochondrial UMIs per cell with `mito_umis`. |
| 11 | `run_empty_drops` | Runs DropletUtils `emptyDrops`. |
| 12 | `make_cds_raw` | Builds the CDS with `load_mm_data`, dropping cells below `umi_cutoff`. |
| 13 | `run_scrublet` | Adds doublet scores to the CDS and writes the `colData` TSV file. |
| 14 | `assign_hash_raw` | Assigns hashes and adds hash names and sequences to the CDS `colData`. |
| 15 | `make_generate_qc_hash`, `make_generate_qc_no_hash` | Makes QC plots and tables with `generate_qc.R`. |
| 16 | `make_experiment_dashboard` | Builds the experiment dashboard in `exp_dash/`. |

Settings used by specific steps:

- **Trimming (step 5).** `trim_galore_rust` runs with
  `-a AAAAAAAA --no_poly_g --three_prime_clip_R1 1`. It writes unaligned BAM
  output and keeps the `CB`, `UB` and `UY` tags. The trim_galore v2
  executable is renamed `bin/trim_galore_rust` for this pipeline.
- **Alignment (step 6).** STARsolo runs with `--soloType CB_UMI_Simple`,
  `--soloFeatures GeneFull_Ex50pAS`, `--soloUMIdedup 1MM_All` and
  `--soloMultiMappers PropUnique`.

## Illumina and Ultima differences

Set `params.sequencing_platform` to `Illumina` or `Ultima`. The platforms
differ as follows:

- **Hash input.** `process_hashes_illumina` reads the merged BAM files.
  `process_hashes_ultima` reads the merged hash-read TSV files (step 2u).
- **Trimming.** Ultima runs skip trimming (step 5).
- **Alignment.** The platforms use different STAR channel functions.
- **Other values.** Any other `sequencing_platform` value stops the run with
  an error.

## Optional steps

Parameters control these steps:

- `run_empty_drops`: runs emptyDrops.
- `run_scrublet`: runs scrublet.
- `hash_dup`: calculates the total hash duplication rate.

See [Parameters](#parameters).


# Installation

## Nextflow

See the Nextflow installation instructions at
<https://www.nextflow.io/docs/latest/install.html>.

*bbi-scirna-analyze* uses Nextflow DSL2 with strict syntax:

- **Nextflow 25.04 and 25.10** need the environment variable
  `NXF_SYNTAX_PARSER=v2`. `run.analyze.sh` sets it.
- **Nextflow 26.04 and later** enable strict syntax by default.

## Cluster

The pipeline runs on an SGE cluster. Each profile in `nextflow.config` sets
`executor = "sge"` and uses two queues:

- `params.queue_short` (default `shendure-short.q`)
- `params.queue_long` (default `shendure-long.q`)

To run at another site, edit the executor, queue names, `module` lines and
per-process resources in `nextflow.config`.

## Software

You can get the software from either of these sources.

**Genome Sciences environment modules.** The `standard` and `megasci`
profiles load these modules:

- samtools 1.19
- python 3.12.1
- sambamba 1.0.1
- R 4.3.2

The pipeline also needs:

- **R packages:** monocle3, DropletUtils, argparse, data.table, igraph
- **Python packages:** scrublet
- **Other:** `jq`, which the provenance logging in `lib/LogUtil.groovy` uses

**Apptainer image.** The image `apptainer/bbi_pipelines_all.sif` has all of
these dependencies installed, for example Python, samtools and Monocle3. Copy
the image to the `apptainer/` directory and run with `-profile apptainer`.
See `apptainer/notes.txt`.

## Prebuilt programs

The `bin/` directory has prebuilt executables for x86_64 CPUs:

- `STAR`
- `process_hashes_illumina`
- `process_hashes_ultima`
- `trim_galore_rust` (trim_galore v2)
- `mito_umis`
- `umis_per_barcode`

They run on the Shendure cluster nodes. You may need to rebuild them for
another CPU architecture, or for CPUs below `cpuid_level` 22. The sections
below explain how.

### STAR

The `align_bams` process runs `bin/STAR`, set by `ext.star_path` in
`nextflow.config`. You can also load STAR from a Genome Sciences module.

STAR 2.7.11b can fail with a segmentation fault on input files with only a
few reads. The patch `patches/star_fix.20261130.patch` fixes this. To build a
patched STAR:

```bash
wget https://github.com/alexdobin/STAR/archive/refs/tags/2.7.11b.tar.gz
tar xzf 2.7.11b.tar.gz
cd STAR-2.7.11b/source
cp <install_dir>/bbi-scirna-analyze/patches/star_fix.20261130.patch .
patch serviceFuns.cpp star_fix.20261130.patch
make STAR
cp STAR <install_dir>/bbi-scirna-analyze/bin/
```

See `STAR-2.7.11b/README.md` for other build options.

Don't have the `samtools/1.19` module loaded while you build STAR. If it's
loaded, the linker uses the samtools htslib in place of the htslib bundled
with STAR, and the build fails.

### trim_galore v2

Build trim_galore v2 from <https://github.com/felixkrueger/trimgalore> by
following the instructions in that repository. Then copy the `trim_galore`
executable to `bin/trim_galore_rust`. The installed version is 2.3.0.

### Rust programs

The `src/` directory holds the Rust source for these programs:

| Program | Version |
|:--------|:--------|
| `process_hashes_illumina` | 0.5.6 |
| `process_hashes_ultima` | 0.4.4 |
| `mito_umis` | 0.1.2 |
| `umis_per_barcode` | 0.1.0 |

To build them:

1. Install Rust. See <https://www.rust-lang.org/tools/install>.
2. Build each program and copy it to `bin/`:

   ```bash
   cd <install_dir>/bbi-scirna-analyze/src
   for prog in process_hashes_illumina process_hashes_ultima mito_umis umis_per_barcode
   do
     (cd $prog && cargo build --release && cp target/release/$prog ../../bin/)
   done
   ```

Build the programs on a newer cluster node, for example s020 on the Shendure
cluster.

`process_hashes_illumina` uses the rust-htslib crate, which compiles htslib
from source. It needs a C compiler and the zlib, bzip2, liblzma and libcurl
development headers.

## Genome data

`bin/genomes_data.json` maps each genome name used in the samplesheet to its
resources. For example:

```json
"Human": {
   "genes_tsv": "/net/bbi/vol1/data/genomes_stage/human/human_rna/latest.genes.bed",
   "star_index": "/net/bbi/vol1/data/genomes_stage/human/human_star_2_7",
   "star_memory": 60
}
```

| Field | Meaning |
|:------|:--------|
| `genes_tsv` | Gene annotation TSV file |
| `star_index` | STAR index directory |
| `star_memory` | Memory for STAR, in GB. Sets the SGE `m_mem_free` request for `align_bams`. |

The defined genomes are Human, Mouse, Barnyard, Zebrafish, Fishbowl_seahub,
Macaque, Human_bcp, Mouse_bcp, Barnyard_bcp and zebrafish_bcp.

To add a genome, add an entry to `bin/genomes_data.json`. To make its
`genes_tsv` file from a GTF file, run:

```bash
scripts/make_genes_tsv.sh <genes.gtf> <genes.tsv>
```

The script reads the `gene_biotype` tag used in Ensembl GTF files. For
GENCODE GTF files, set `GENE_BIOTYPE="gene_type"` in the script.


# Running the pipeline

## 1. Run demultiplexing first

Run *bbi-scirna-demux* (Illumina) or *bbi-scirna-demux-ult* (Ultima) first.
*bbi-scirna-analyze* reads its input from `<output_dir>/demux_out`, so
`output_dir` must be the demux run output directory.

## 2. Inputs

- **Samplesheet JSON.** Made by `scirna_samplesheet.py` in *bbi-scirna-demux*.
  - The JSON fields include `sample_id`, `ranges`, `lanes`, `genome`,
    `hash_file`, `process_group`, `sequencer_class`, `level` and
    `number_lanes`.
  - The CSV samplesheet columns are `sample_name`, `genome`, `rt_wells`,
    `p7_wells`, `p5_wells`, `lanes` and `process_group`.
  - The `tests/samplesheet*.csv` and `tests/samplesheet*.json` files are
    examples.
- **Hash sheet.** All entries for a sample in a process group must use the
  same `hash_file`. The file has three columns separated by tabs. The
  columns are (1) hash sequence name, (2) hash oligo sequence, and (3)
  the integer '1'. The third column is a vestige from earlier work and is
  not used by this pipeline.

## 3. Make an experiment.config file

Copy `experiment.config.template` to `experiment.config` in your run
directory, and fill in the values:

```groovy
params.illumina_run_dir = '<path to sequencer run output directory>'
params.samplesheet_json = '<path to samplesheet.json file>'
params.output_dir = '<path to processing run output directory>'

params.run_scrublet = true
params.run_empty_drops = true
params.sequencing_platform = '<sequencing platform: either "Illumina" or "Ultima">'
```

- The *bbi-scirna-demux* pipelines use the same `experiment.config` file.
- Only the demux pipelines use `params.illumina_run_dir`.
- `params.output_dir` must be the demux run output directory.
- You can also set any of the optional parameters in
  [Parameters](#parameters).

## 4. Run the pipeline

Copy `run.analyze.sh` to your run directory. Edit the `NEXTFLOW` and `MAIN_NF`
paths to point to your Nextflow executable and your *bbi-scirna-analyze*
`main.nf` file. Then run:

```bash
./run.analyze.sh
```

The script runs:

```bash
export NXF_SYNTAX_PARSER=v2
nextflow run main.nf -c experiment.config -w work_analyze \
    -with-trace trace.analyze.<timestamp>.tsv -resume
```

The work directory is `work_analyze/`. The script has a commented-out line
that runs the pipeline with the Apptainer image (`-profile apptainer`).

## 5. Profiles

| Profile | Use |
|:--------|:----|
| `standard` | The default. Software comes from Genome Sciences modules. |
| `megasci` | MegaSci sequencing runs. Uses more memory for some processes; edit the values as needed. |
| `apptainer` | All processes run in `apptainer/bbi_pipelines_all.sif`. |

Choose a profile with `-profile <name>`.

## 6. Failures and resuming

The profiles set `errorStrategy = "finish"`. When a task fails, running tasks
finish but no new tasks start. The profiles also set `maxForks = 50`.

To resume a run, run `run.analyze.sh` again in the same run directory. The
script passes `-resume`, so Nextflow reuses the cached results and reruns only
the tasks that failed, didn't finish, or have changed inputs or code. Keep
the `.nextflow/` and `work_analyze/` directories.

To resume from an earlier run, list the run names with `nextflow log`. Then
run the pipeline with `-resume <run_name>`.


# Parameters

Set parameters in `experiment.config`. The comments in `main.nf` describe
each one.

| Parameter | Default | Description |
|:----------|:--------|:------------|
| `samplesheet_json` | *required* | Path to the samplesheet JSON file. |
| `output_dir` | *required* | The demux and analyze run output directory. |
| `sequencing_platform` | `'Illumina'` | `'Illumina'` or `'Ultima'`. |
| `align_cpus` | `8` | CPUs (slots) for STAR, capped at 8. |
| `umi_cutoff` | `100` | Minimum UMIs per cell. Used by `make_cds.R`, `make_cellread_statistics.py`, `make_umi_cell_counts_statistics.py` and `generate_qc.R`. |
| `fdr_cutoff` | `0.01` | `make_umi_cell_counts_statistics.py` drops cells with a higher emptyDrops FDR from the dashboard statistics. |
| `hash_umi_cutoff` | `5` | `assign_hash.R` uses it to select background cells. |
| `hash_ratio` | `false` | When not `false`, `assign_hash.R` removes cells below this top-to-second-best hash ratio. |
| `hash_dup` | `false` | `'p5'` or `'pcr_plate'`: how `calc_tot_hash_dup.R` groups cells. `false` skips the calculation. |
| `run_empty_drops` | `true` | Run emptyDrops. |
| `run_scrublet` | `true` | Run scrublet. |
| `cpuid_level` | `22` | Minimum x86 CPU ID level for the alignment nodes. |
| `queue_short`, `queue_long` | set per profile | SGE queues. |

These parameters are set automatically:

- `bin_dir` and `raw_log_dir` are derived from other values. There's no
  reason to change them.
- `object_map.*` is internal. Don't change it.


# Output

## Directory layout

Output goes in subdirectories of `output_dir`. The pipeline writes the files
for each sample in a directory named `<sample>-<NNN>`, where `NNN` is the
process group padded with zeros to three digits, for example `Sample01-001`.

```
<output_dir>/
|-- analyze_out/<sample>-<NNN>/   per-sample results (see below)
|-- json_files/                   intermediate JSON work lists
|-- raw_log/<process>/<index>/    version.json provenance files
`-- exp_dash/                     experiment dashboard
```

Each `analyze_out/<sample>-<NNN>/` directory holds:

- aligned BAM files
- STARsolo statistics
- count matrices
- UMI counts
- emptyDrops output
- the CDS (`*_cds.raw.mobs`) and its `colData` TSV file
- scrublet output
- hash files
- trimming reports in `trim_galore/` (Illumina only)
- QC PNG and TXT files

## Output files

See [output_files.md](output_files.md) (or `output_files.pdf`) for a reference table of the output files: format, contents, producing process, and when each file is written.

## CDS colData columns

Hash assignment adds these columns to the CDS `colData`:

| Column | Description |
|:-------|:------------|
| `hash_umis` | Hash UMIs in the cell |
| `pval`, `qval` | Hash assignment p-value and q-value |
| `top_to_second_best_ratio` | Ratio of the top hash's UMIs to the second-best hash's UMIs |
| `top_oligo` | Name of the top hash |
| `top_oligo_seq` | Sequence of the top hash |
| `best_hash_umi` | UMIs of the top hash |
| `second_best_hash_umi` | UMIs of the second-best hash |

The `colData` also has the scrublet columns and the well and plate columns.

## Experiment dashboard

The `exp_dash` directory contains an html dashboard of the run results.

# Repository layout

| Path | Contents |
|:-----|:---------|
| `main.nf` | Workflow definition |
| `nextflow.config` | Profiles and per-process resources |
| `run.analyze.sh` | Launch script (copy and edit) |
| `experiment.config.template` | Template for `experiment.config` |
| `modules/` | Nextflow process definitions |
| `bin/` | Scripts and executables that the processes run |
| `bin/skeleton_dash/` | Template for the experiment dashboard |
| `lib/` | `LogUtil.groovy`, which writes the provenance files |
| `src/` | Rust source for the helper programs |
| `scripts/` | Utility scripts |
| `data/` | Adapter FASTA files |
| `apptainer/` | Location for the Apptainer image |
| `patches/` | The STAR source patch |
| `tests/` | Test samplesheets and reference JSON files |
| `tools/` | Checking tools |


# Scripts in bin/

## JSON work-list builders

The `make_*_json.py` scripts read the samplesheet and write the JSON work
lists that the pipeline reads:

- `make_sample_map_json.py`
- `make_merge_demux_json.py`
- `make_merge_hash_reads_json.py`
- `make_process_hashes_json.py`
- `make_trim_bam_json.py`
- `make_star_align_json.py`
- `make_merge_align_json.py`
- `make_umi_counts_json.py`

## Processing scripts

| Script | Purpose |
|:-------|:--------|
| `cat_sparse_matrix.py` | Concatenates MatrixMarket matrices by cell. |
| `merge_starsolo_reports.py` | Merges the STARsolo reports. |
| `split_starsolo_stats.py` | Extracts the columns used downstream from the STARsolo `CellReads.stats` file. |
| `run_emptyDrops.R` | Runs DropletUtils emptyDrops. |
| `make_cds.R` | Builds the Monocle3 CDS. |
| `run_scrublet.py` | Calculates scrublet doublet scores. |
| `add_scrublet_to_cds.R` | Adds the scrublet scores to the CDS. |
| `assign_hash.R` | Assigns hashes to cells and adds hash names and sequences to the `colData`. |
| `generate_qc.R` | Makes QC plots and tables. |
| `make_exp_dash_data_js.py` | Writes the data file for the experiment dashboard. |

> **TODO:** Add the remaining scripts in `bin/`.

## Data files

- `bin/illumina_adapters.fa` and `data/*.fasta`: adapter sequences
- `bin/channel_dummy.xxx`: placeholder input for an empty Nextflow channel
