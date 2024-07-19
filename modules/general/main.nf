process RUN_COPLA{
    debug true

    label 'process_long'

    container params.container1 // Container with all required software

    tag "Processing ${meta['name']}"

    publishDir "$out_folder", mode: 'copy'

    stageInMode 'symlink'

    input:
    tuple val(meta), path(nucleotide), path(amino_acid)
    val out_folder
    path copla_bin_file
    val copla_refgraph
    val copla_reflist
    val copla_t
    val copla_k
    val copla_p
    val copla_c
    val copla_o
    val copla_f
    val copla_g
    val copla_s

    output:
    val meta, emit: ch_copla_meta
    path "${meta.name}_output/*", emit: ch_copla_output

    script:
    database_prefix = '/opt/copla/databases'
    if(amino_acid==[]){
        run_command = "bin/copla.py $nucleotide $database_prefix/$copla_refgraph $database_prefix/$copla_reflist ${meta.name}_output -t '$copla_t' -k '$copla_k' -p '$copla_p' -c '$copla_c' -o '$copla_o' -f '$copla_f' -g '$copla_g' -s '$copla_s'"
        
    }else{
        run_command = "bin/copla.py $nucleotide $database_prefix/$copla_refgraph $database_prefix/$copla_reflist ${meta.name}_output -a $amino_acid -t '$copla_t' -k '$copla_k' -p '$copla_p' -c '$copla_c' -o '$copla_o' -f '$copla_f' -g '$copla_g' -s '$copla_s'"
    }
    
    """
    # Need to copy copla bin for programs to work correctly due to them containing relative paths...
    # /opt/startup.sh
    bash --version
    
    # Activate conda correctly
    export COMSPEC=''
    export ZSH_VERSION=''

    source /opt/conda/etc/profile.d/conda.sh
    conda activate copla

    
    tar -xzf $copla_bin_file
    $run_command

    """    
}