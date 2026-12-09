/*
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths
import groovy.json.JsonOutput
import groovy.json.JsonSlurper
*/

// params.samplesheet_json is the path to the samplesheet.json file
// define it in the experiment.config file
params.samplesheet_json = ''

// params.output_dir is the path to the pipeline output directory
// define it in the experiment.config file
params.output_dir = ''

// params.sequencing_platform is either 'Illumina' or 'Ultima'
params.sequencing_platform = 'Illumina'

// number of cpus/slots for alignment process
params.align_cpus = 8

// used in the bin/make_cds.R, bin/make_cellread_statistics.py,
// bin/make_umi_cell_counts_statistics.py, and
// bin/generate_qc.R scripts
//
// make_cds.R: removes low UMI count cells in monocle3::load_mm_data
// make_cellread_statistics.py: removes low UMI count cells from STARsolo CellReads.stats data
// make_umi_cell_counts_statistics.py: removes low UMI count cells in exp_dash statistics
// generate_qc.R: writes umi_cutoff value to <sample_name>_umi_cutoff.txt file
params.umi_cutoff = 100

// used in the bin/make_umi_cell_counts_statistics.py script
// removes high FDR cells in exp_dash statistics
params.fdr_cutoff = .01

// used in the bin/assign_hash.R script
// assign_hash.R: used to select cells with background UMI counts
params.hash_umi_cutoff = 5

// used in the bin/assign_hash.R script
// assign_hash.R: remove cells with less than top to second best
// hash ratio cutoff if args$hash_ratio is not false
params.hash_ratio = false

// used in the bin/calc_tot_hash_dup.R script
// calc_tot_hash_dup.R: determines how the cell are grouped for counting
params.hash_dup = false //Default is false. Other options are "p5" or "pcr_plate".

// run emptyDrops (true or false)
params.run_empty_drops = true

// run scrublet (true or false)
params.run_scrublet = true

// minimum x86/x86-64 processor cpuid value for aligner process
params.cpuid_level = 22


/*
** There is likely no reason to change the params below.
*/
params.bin_dir = workflow.projectDir + '/bin'
params.raw_log_dir= "${params.output_dir}/raw_log"


/*
** A naive effort to store global values. Do not change
** this params value.
*/
params.object_map = [:]

/*
** For the maps below, the keys are filenames
** and the values are absolute paths to the
** files given by the key. Do not change these
** params values.
*/
params.object_map.merge_bam_map = [:]
params.object_map.process_hashes_map = [:]
params.object_map.trim_bam_map = [:]
params.object_map.merge_align_bam_map = [:]
params.object_map.cat_matrices_raw_map = [:]


/*
** Import modules after defining params.* so that
** the parameters are accessible in the modules.
*/
include { make_sample_map_json } from './modules/make_sample_map_json.nf'
include { make_merge_demux_json } from './modules/make_merge_demux_json.nf'
include { merge_demux } from './modules/merge_demux.nf'
include { make_merge_hash_reads_json } from './modules/make_merge_hash_reads_json.nf'
include { merge_hash_reads } from './modules/merge_hash_reads.nf'
include { make_process_hashes_json } from './modules/make_process_hashes_json.nf'
include { process_hashes; cat_hashes; process_hashes_function; hash_umi_knee_plot; calc_tot_hash_dup; assign_hash_raw } from './modules/process_hashes.nf'
include { make_trim_bam_json } from './modules/make_trim_bam_json.nf'
include { trim_bams; trim_bam_function; aggregate_trimmer_logs } from './modules/trim_bams.nf'
include { make_star_align_json } from './modules/make_star_align_json.nf'
include { align_bams; align_bam_illumina_function; align_bam_ultima_function } from './modules/align_bams.nf'
include { make_merge_align_json } from './modules/make_merge_align_json.nf'
include { merge_align; merge_align_function } from './modules/merge_align.nf'
include { merge_starsolo_reports; merge_starsolo_reports_function } from './modules/merge_starsolo_reports.nf'
include { split_starsolo_stats } from './modules/split_starsolo_stats.nf'
include { cat_matrices_raw; cat_matrices_raw_function } from './modules/cat_matrices.nf'
include { make_umi_counts_json } from './modules/make_umi_counts_json.nf'
include { make_umi_counts; make_umi_counts_function} from './modules/make_umi_counts.nf'
include { make_cds_raw } from './modules/make_cds.nf'
include { run_scrublet } from './modules/run_scrublet.nf'
include { run_empty_drops } from './modules/run_empty_drops.nf'
include { make_generate_qc_hash; make_generate_qc_no_hash } from './modules/make_generate_qc.nf'
include { make_experiment_dashboard } from './modules/make_experiment_dashboard.nf'


/*
** Functions.
*/

/*
** Set up channels from JSON map contents.
*/
def merge_demux_function(item) {
  def sample_name = item['sample_name']
  def out_name = item['out_file']
  def in_file_list = item['in_file_list']
  return([sample_name, out_name, in_file_list])
}

/*
** This is used for Ultima data sets.
*/
def merge_hash_reads_function(item) {
  def sample_name = item['sample_name']
  def out_name = item['out_file']
  def in_file_list = item['in_file_list']
  return([sample_name, out_name, in_file_list])
}

/*
** Read JSON file into the corresponding lists + maps.
*/
def read_json(filename) {
  def file_json = new File(filename.toString())
  def json_text = file_json.getText()
  def json_slurper = new groovy.json.JsonSlurper()
  def json_object = json_slurper.parseText(json_text) 
  return(json_object)
}

/*
** Convert a list of maps to a map of maps.
*/
def maps_list_to_maps_map(maps_list) {
  def maps_map = [:]
  maps_list.each{ inner_map ->
    def sample_name = inner_map['sample_name']
    maps_map[sample_name] = inner_map
  }
  return(maps_map)
}

/*
** Convert a list of maps into a Nextflow channel.
*/
def sample_maps_split_function(item) {
  def sample_name = item['sample_name']
  return([sample_name, item])
}

/*
** Trim tuple by removing first element.
*/
def trim_tuple_function(item) {
  def trim_tuple = item.drop(1)
  return(trim_tuple)
}

/*
** Check for required param values.
*/
def check_required_params() {
  def required = ['samplesheet_json', 'output_dir']
  def missing = required.findAll { name ->
    def value = params[name]
    !(value instanceof CharSequence) || value.toString().trim().isEmpty()
  }
  if( missing ) {
    error("Error: required parameter(s) not set: " + missing.collect { "params.${it}" }.join(', ') +
          ". Set them in your experiment.config file.")
  }

  def samplesheet = file(params.samplesheet_json)
  if( !samplesheet.exists() ) {
    error("Error: samplesheet_json file not found: ${params.samplesheet_json}")
  }
}


/*
* Run pipeline.
*/
workflow {

  def demux_out = "${params.output_dir}/demux_out"
  def genomes_data_file = "${params.bin_dir}/genomes_data.json"
  def dummy_file = "${params.bin_dir}/channel_dummy.xxx"


  /*
  ** Check required params.
  */
  check_required_params()

  /*
  ** Make a samplesheet file channel.
  */
  def samplesheet_file = channel.fromPath(params.samplesheet_json)

  /*
  ** Make a JSON file with sample-specific values.
  */
  make_sample_map_json(samplesheet_file, genomes_data_file)
  make_sample_map_json.out.sample_maps.splitJson().map {it -> sample_maps_split_function(it)}.set{sample_maps_split}

  /*
  ** Set up and run samtools to merge (unaligned) input BAM files.
  */
  make_merge_demux_json(samplesheet_file, "$demux_out")
  make_merge_demux_json.out.json.splitJson().map {it -> merge_demux_function(it)}.set{merge_demux_channel_in}
  merge_demux(merge_demux_channel_in)

  if(params.sequencing_platform == "Ultima") {
    /*
    ** Set up and run hash read TSV file merge.
    */
    make_merge_hash_reads_json(samplesheet_file, "$demux_out")
    make_merge_hash_reads_json.out.json.splitJson().map {it -> merge_hash_reads_function(it)}.set{merge_hash_reads_channel_in}
    merge_hash_reads(merge_hash_reads_channel_in)
  }

/*
 * COORDINATION OF DYNAMIC BAM PATHS
 * ---------------------------------
 * Goal: Pass the absolute paths of merged BAM files to the 'trim_bams' process.
 * 
 * Challenge: The absolute paths in the Nextflow work directory are unknown until 
 * the 'merge_demux' process finishes execution.
 *
 * Implementation Details:
 * - Global State: We use 'params.object_map.merge_bam_map' as a lookup table to 
 *   store the mapping of [filename -> absolute_path].
 * - Data Flow: 
 *   a. The .map() operator extracts paths from the 'merge_demux' output and 
 *      updates the global map.
 *   b. A Groovy function reads JSON configuration files (which contain only 
 *      filenames) and replaces those names with the resolved paths from the map.
 *   c. If the channel contains tuples, the function subscripts the tuple to 
 *      access the required filename element.
 * - Execution Order: To prevent race conditions, the 'make_trim_bam_json' process 
 *   is gated by the 'make_trim_bam_json_sync' channel. This ensures the 
 *   global map is fully populated before the JSON-to-channel conversion begins.
 */

  if(params.sequencing_platform == "Illumina") {
    merge_demux.out.bam.map {
      path ->
        def file_base_name = path.toString().tokenize('/').last()
        params.object_map.merge_bam_map[file_base_name] = path
        return( "OK" )
    }.collect().set { make_trim_bam_json_sync }

    merge_demux.out.bam.map {
      path ->
        def file_base_name = path.toString().tokenize('/').last()
        params.object_map.process_hashes_map[file_base_name] = path
        return("OK")
    }.collect().set { make_process_hashes_json_sync }
  }
  else
  if(params.sequencing_platform == "Ultima") {
    merge_demux.out.bam.map {
      path ->
        def file_base_name = path.toString().tokenize('/').last()
        params.object_map.merge_bam_map[file_base_name] = path
        return( "OK" )
    }.collect().set { make_star_align_json_sync }

    merge_hash_reads.out.hash_reads.map {
      path ->
        def file_base_name = path.toString().tokenize('/').last()
        params.object_map.process_hashes_map[file_base_name] = path
        return("OK")
    }.collect().set {make_process_hashes_json_sync }
  }
  else {
    error("Error: unrecognized sequencing_platform value: " + params.sequencing_platform + ".")
  }

  /*
  ** Check for hash read runs: set up JSON file, process reads, and make make output.
  ** Notes:
  **   o  use params.object_map.merge_bam_map so that this process
  **      waits for completion of merge_demux. This is necessary
  **      for finding the required paths in the work
  **      directory.
  */
  make_process_hashes_json(samplesheet_file, make_process_hashes_json_sync)
  make_process_hashes_json.out.json.splitJson().filter{it -> it.size() > 0}.map {it -> process_hashes_function(it)}.set{process_hashes_channel_in}
  process_hashes(process_hashes_channel_in)

  process_hashes.out.hash_matrix.groupTuple().join(process_hashes.out.hash_cells.groupTuple()).join(process_hashes.out.hash_hashes.groupTuple()).join(process_hashes.out.hash_umis_per_cell.groupTuple()).join(process_hashes.out.hash_dup_per_cell.groupTuple()).join(process_hashes.out.hash_reads_per_cell.groupTuple()).join(process_hashes.out.hash_assigned_table.groupTuple()).join(process_hashes.out.hash_log.groupTuple()).set{cat_hashes_in}
  cat_hashes(cat_hashes_in)

  hash_umi_knee_plot(cat_hashes.out.hash_umis_per_cell)
  calc_tot_hash_dup(cat_hashes.out.hash_dup_per_cell)

  if(params.sequencing_platform == "Illumina") {
    /*
    ** Set up and run (trim_galore) read trimming.
    */
    make_trim_bam_json(samplesheet_file, make_trim_bam_json_sync)
    make_trim_bam_json.out.json.splitJson().map {it -> trim_bam_function(it)}.set{trim_bam_channel_in}
    trim_bams(trim_bam_channel_in)
  
    /*
    ** Aggregate trimmer logs.
    */
    trim_bams.out.trimmer_logs.groupTuple().set { aggregate_trimmer_logs_channel_in }
    aggregate_trimmer_logs(aggregate_trimmer_logs_channel_in)
  
    /*
    ** Set up and run STAR aligner in STARsolo mode.
    */
    trim_bams.out.trimmed_bams.map {
      path ->
        def file_base_name = path.toString().tokenize('/').last()
        params.object_map.trim_bam_map[file_base_name] = path
        return("OK")
    }.collect().set { make_star_align_json_sync }
  }

  make_star_align_json(samplesheet_file, make_star_align_json_sync)
  if(params.sequencing_platform == "Illumina") {
    make_star_align_json.out.json.splitJson().map {it -> align_bam_illumina_function(it)}.combine(sample_maps_split, by: 0).set{align_bam_channel_in}
  }
  else
  if( params.sequencing_platform == "Ultima") {
    make_star_align_json.out.json.splitJson().map {it -> align_bam_ultima_function(it)}.combine(sample_maps_split, by: 0).set{align_bam_channel_in}
  }
  else {
    error("Error: unrecognized sequencing_platform value: " + params.sequencing_platform + ".")
  }
  align_bams(align_bam_channel_in)

  /*
  ** Set up and merge aligned BAM files.
  ** Use the same strategy as above for finding
  ** the STAR BAM file paths.
  */
  align_bams.out.starsolo.map {
    path ->
      def dir_base_name = path.toString().tokenize('/').last()
      params.object_map.merge_align_bam_map[dir_base_name] = path
      return("OK")
  }.collect().set { make_merge_align_json_sync }

  make_merge_align_json(samplesheet_file, make_merge_align_json_sync)
  make_merge_align_json.out.json.splitJson().map {it -> merge_align_function(it)}.set{merge_align_channel_in}
  merge_align(merge_align_channel_in)

  /*
  ** Set up and merge STARsolo results.
  ** Notes:
  **   o  reuse the make_merge_align_json JSON file because
  **      the JSON file refers to the STARsolo output directory
  **      where all of the STARsolo results are stored.
  */
  make_merge_align_json.out.json.splitJson().map {it -> merge_starsolo_reports_function(it)}.set{merge_starsolo_reports_channel_in}
  merge_starsolo_reports(merge_starsolo_reports_channel_in)

  /*
  ** Split out selected columns from CellReads.stats.
  */
  split_starsolo_stats(merge_starsolo_reports.out.cell_reads_stats)

  /*
  ** Concatenate MM counts matrices.
  **
  */
  make_merge_align_json.out.json.splitJson().map {it -> cat_matrices_raw_function(it)}.set{cat_matrices_raw_channel_in}
  cat_matrices_raw(cat_matrices_raw_channel_in)

  /*
  ** Make cat_matrices_raw_map map with matrix file paths.
  */
  cat_matrices_raw.out.raw_matrix.map {
    def tup ->
      def cells_path = tup[1]
      def cells_base_name = cells_path.toString().tokenize('/').last()
      params.object_map.cat_matrices_raw_map[cells_base_name] = cells_path

      def features_path = tup[2]
      def features_base_name = features_path.toString().tokenize('/').last()
      params.object_map.cat_matrices_raw_map[features_base_name] = features_path

      def matrix_path = tup[3]
      def matrix_base_name = matrix_path.toString().tokenize('/').last()
      params.object_map.cat_matrices_raw_map[matrix_base_name] = matrix_path
      return("OK")
  }.collect().set { make_umi_counts_json_sync }

  /*
  ** Calculate UMIs per cell.
  ** Need
  **   o  concatenated matrix
  **   o  genome info
  */
  make_umi_counts_json(samplesheet_file, make_umi_counts_json_sync)
  make_umi_counts_json.out.umi_counts.splitJson().map {it -> make_umi_counts_function(it)}.join(sample_maps_split).set{make_umi_counts_in}
  make_umi_counts(make_umi_counts_in)

  /*
  ** Run emptyDrops function.
  */
  run_empty_drops(cat_matrices_raw.out.raw_matrix)

  /*
  ** Make CDS objects.
  **   Inputs:
  **    tuple val(sample_name), path(cells), path(features), path(matrix)
  **    val(out_file)
  */
  cat_matrices_raw.out.raw_matrix.join(split_starsolo_stats.out.counts_per_cell).join(run_empty_drops.out.empty_drops_rds).join(make_umi_counts.out.umi_counts_tsv).join(sample_maps_split).set{make_cds_raw_in}
  make_cds_raw(make_cds_raw_in, 'counts_raw', params.umi_cutoff)

  /*
  ** Run scrublet.
  */
  run_scrublet(make_cds_raw.out.cds.join(sample_maps_split))

  /*
  ** Assign hashes to cells and update cds.
  */
  // cat_hashes.out.hash_matrix.join(process_hashes.out.hash_hashseq_map).join(split_starsolo_stats.out.counts_per_cell).join(run_scrublet.out.cds).set{assign_hash_raw_channel_in}
  cat_hashes.out.hash_matrix.join(process_hashes.out.hash_hashseq_map.unique {it[0]}).join(split_starsolo_stats.out.counts_per_cell).join(run_scrublet.out.cds).set{assign_hash_raw_channel_in}
  assign_hash_raw(assign_hash_raw_channel_in)

  /*
  ** Run generate_qc.R.
  */
  assign_hash_raw.out.mobs.join(run_empty_drops.out.empty_drops_rds).join(sample_maps_split).set{make_generate_qc_hash_in}
  make_generate_qc_hash(make_generate_qc_hash_in, params.umi_cutoff)
  run_scrublet.out.cds.join(run_empty_drops.out.empty_drops_rds).join(sample_maps_split).set{make_generate_qc_no_hash_in}
  make_generate_qc_no_hash(make_generate_qc_no_hash_in, params.umi_cutoff)

  /*
  ** Make experiment dashboard.
  ** Notes:
  **   o  the merge_starsolo_reports.out.cell_reads_stats, make_umi_counts.out.umi_counts_tsv,
  **      and run_empty_drops.out.empty_drops_fdr channels, each have a tuple consisting of a
  **      val() and a single path() with one file.
  **   o  the make_generate_qc_hash.out.qc_png and make_generate_qc_no_hash.out.qc_png channels
  **      have a tuple consisting of a val() and a path() consisting of a list of files. I
  **      need to extract the files from the path() list using flatMap{ it -> it[0] }. There
  **      is likely a more succint strategy...
  */
  make_generate_qc_hash.out.qc_png.concat(make_generate_qc_no_hash.out.qc_png).map {it -> trim_tuple_function(it) }.flatMap{ it -> it[0] }.collect().set{ make_experiment_dashboard_png_channel_in }
  make_generate_qc_hash.out.qc_txt.concat(make_generate_qc_no_hash.out.qc_txt).map {it -> trim_tuple_function(it) }.flatMap{ it -> it[0] }.collect().set{ make_experiment_dashboard_txt_channel_in }
  cat_hashes.out.hash_read_rate.map {it -> trim_tuple_function(it) }.collect().ifEmpty(file(dummy_file)).set{ make_experiment_dashboard_cat_hashes_channel_in }

 
  make_experiment_dashboard(merge_starsolo_reports.out.cell_reads_stats.map {it -> trim_tuple_function(it) }.collect(),
                            merge_starsolo_reports.out.starsolo_summary.map {it -> trim_tuple_function(it) }.collect(),
                            make_umi_counts.out.umi_counts_tsv.map {it -> trim_tuple_function(it) }.collect(),
                            run_empty_drops.out.empty_drops_fdr.map {it -> trim_tuple_function(it) }.collect(),
                            make_experiment_dashboard_cat_hashes_channel_in,
                            make_experiment_dashboard_png_channel_in,
                            make_experiment_dashboard_txt_channel_in,
                            make_sample_map_json.out.sample_maps,
                            params.umi_cutoff,
                            params.fdr_cutoff)
}

