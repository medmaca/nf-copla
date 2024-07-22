/*
Pipeline to run COPLA (using code from https://github.com/santirdnd/COPLA)
*/

include { RUN_COPLA } from './modules/general'

workflow {

    /*
    Setup
    */
    // ch_out_folder = Channel.value(params.out_folder)


    /*
    Load list of files to process
    */
    Channel.fromPath(params.sample_sheet)
    .splitCsv (header: true)
    | map {
        meta ->
        if(meta.amino_acid == ""){
            meta.amino_acid = []
        }
        // meta2 = [name:meta.name, ]
        meta << [name:meta.name ]
        meta.replaceAll((k,v) -> (v == '')? '-': v)
        
        [meta, meta.nucleotide, meta.amino_acid]
        

    } // | view
    | set { ch_samples }

    

    /*
    Run Copla
    */
    RUN_COPLA(
        ch_samples,
        params.outdir,
        params.copla_bin_file,
        params.copla_refgraph,
        params.copla_reflist,
    )

}