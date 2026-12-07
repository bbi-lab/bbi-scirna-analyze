#!/bin/bash

#
# Edit the NEXTFLOW path to your Nextflow installation.
#
NEXTFLOW="/path/to/Nextflow"

#
# Edit the MAIN_NF path to the main.nf file in your
# bbi-scirna-analyze installation.
#
MAIN_NF="path/to/bbi-scirna-analyze/main.nf"


NOW=`date '+%Y%m%d_%H%M%S'`
WORK_DIR="$PWD/work_analyze"
TRACE_FILE="$PWD/trace.analyze.${NOW}.tsv"
CONFIG_FILE="$PWD/experiment.config"

export NXF_SYNTAX_PARSER=v2

$NEXTFLOW run $MAIN_NF -c $CONFIG_FILE -w $WORK_DIR -with-trace $TRACE_FILE  -resume
#
# or, to use an apptainer container,
#
# $NEXTFLOW run $MAIN_NF -c $CONFIG_FILE -w $WORK_DIR -with-trace $TRACE_FILE -profile apptainer -resume
