# bbi-scirna-analyze

*bbi-scirna-analyze* is a Nextflow pipeline that processes single-cell
combinatorial-indexing RNA-seq data. It reads the unaligned BAM files written
by the *bbi-scirna-demux* pipeline (Illumina) or the *bbi-scirna-demux-ult*
pipeline (Ultima). It trims and aligns the reads, and it produces:

- Monocle3 CDS objects
- hash assignments
- QC plots
- an experiment dashboard

```
bbi-scirna-demux / bbi-scirna-demux-ult  ->  bbi-scirna-analyze  ->  downstream analysis
```

## Documentation

- [docs/manual.md](docs/manual.md) ([PDF](docs/manual.pdf)): installation,
  pipeline steps, parameters, output layout and repository layout.
- [docs/output_files.md](docs/output_files.md) ([PDF](docs/output_files.pdf)):
  a reference table of the output files.

## Pipeline steps

For each sample, the pipeline:

1. merges the demultiplexed BAM files
2. counts hash UMIs per cell
3. trims the reads with trim_galore v2 (Illumina only)
4. aligns them with STARsolo
5. builds the count matrix and a Monocle3 CDS
6. runs emptyDrops and scrublet
7. assigns hashes
8. makes QC plots and an experiment dashboard

See [Pipeline overview](docs/manual.md#pipeline-overview) for the Nextflow
processes in each step.

## Requirements

- Nextflow with DSL2 strict syntax. Nextflow 25.04 and 25.10 need
  `NXF_SYNTAX_PARSER=v2`, which `run.analyze.sh` sets.
- An SGE cluster. The profiles in `nextflow.config` are set up for the
  Shendure queues.
- The dependencies, either from Genome Sciences environment modules or the
  Apptainer image `apptainer/bbi_pipelines_all.sif` (`-profile apptainer`).

`bin/` has prebuilt executables for x86_64: STAR, trim_galore v2 and the Rust
programs. To rebuild them, see [Installation](docs/manual.md#installation).

## Quick start

1. Run *bbi-scirna-demux* or *bbi-scirna-demux-ult* first. This pipeline
   reads its input from `<output_dir>/demux_out`.
2. In your run directory, copy `experiment.config.template` to
   `experiment.config` and fill in the values:

   ```groovy
   params.samplesheet_json = '<path to samplesheet.json file>'
   params.output_dir = '<path to processing run output directory>'
   params.sequencing_platform = 'Illumina'   // or 'Ultima'
   ```

   `output_dir` must be the demux run output directory.
3. Copy `run.analyze.sh` to the run directory and edit its `NEXTFLOW` and
   `MAIN_NF` paths. Then run:

   ```bash
   ./run.analyze.sh
   ```

To resume after a failure, run `./run.analyze.sh` again in the same
directory. It passes `-resume`.

See [Parameters](docs/manual.md#parameters) for the optional settings.

## Output

```
<output_dir>/
|-- analyze_out/<sample>-<NNN>/   per-sample results
|-- json_files/                   intermediate JSON work lists
|-- raw_log/<process>/<index>/    version.json provenance files
`-- exp_dash/                     experiment dashboard
```

The main per-sample results are the CDS `<sample>-<NNN>_cds.raw.mobs` (or
`<sample>-<NNN>_hash_cds.raw.mobs` for hashed samples) and the QC plots. See
[docs/output_files.md](docs/output_files.md) for every file.
