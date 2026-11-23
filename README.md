# nf-copla

A small Nextflow (DSL2) pipeline that runs [COPLA](https://github.com/santirdnd/COPLA) on a batch of plasmid sequences listed in a sample sheet, one containerised task per plasmid.

All of the scientific work is done by COPLA itself, written by Santiago Redondo-Salvo and colleagues (de la Cruz lab). This repository only wraps it so that many plasmids can be processed locally or on a SLURM cluster without installing COPLA's dependencies by hand. Please cite the original authors (see [Citation](#citation)) if you use it.

## What COPLA does

COPLA is a taxonomic classifier of plasmids. Given a plasmid's nucleotide sequence it predicts the Plasmid Taxonomic Unit (PTU) that the plasmid belongs to:

1. It calculates average nucleotide identity (ANI) between the query and a reference set of RefSeq84 plasmids.
2. It inserts the query into the reference plasmid network and re-clusters the network with sHSBM, the stochastic block model method used to define PTUs.
3. It assigns the query to a known PTU, to a new putative PTU (`PTU-?`), or leaves it unclassified (`-`), and reports a score that measures how stable the clustering was when the query was added. The COPLA authors recommend a score of at least 90% before accepting an assignment.

Alongside the PTU it reports the plasmid's size, relaxase (MOB) type from MOBscan, mating pair formation (MPF) type from CONJScan (via MacSyFinder), replicon type from PlasmidFinder, and antimicrobial resistance genes from CARD. If the host taxonomy is supplied, COPLA also warns when the query widens the host range of its assigned PTU.

The [upstream README](https://github.com/santirdnd/COPLA#how-copla-works) explains the possible prediction outcomes and how to interpret the score; read it before interpreting results.

## How the pipeline works

```mermaid
flowchart LR
    accTitle: nf-copla data flow
    accDescr: Each sample sheet row becomes one RUN_COPLA task, which uses the bundled COPLA scripts and the container, and writes one output folder per plasmid.
    sample_sheet[/"Sample sheet (CSV)"/] --> run_copla[["RUN_COPLA, one task per row"]]
    bin_archive[/"data/bin.tar.gz (COPLA scripts)"/] --> run_copla
    copla_image[("Container mcare/copla_v0.3 (tools and databases)")] -.-> run_copla
    run_copla --> result_folders[/"outdir/name_output/"/]
```

- `main.nf` reads the sample sheet and emits one item per row. Empty cells are replaced with `-`, COPLA's own "unknown" value.
- `modules/general/main.nf` defines `RUN_COPLA`, which unpacks `data/bin.tar.gz` into the task directory, activates the `copla` conda environment inside the container and runs `bin/copla.py`. COPLA's summary is printed to the console as each task finishes.
- Each task's `<name>_output/` folder is copied into `--outdir`.

### Why `data/bin.tar.gz` exists

COPLA's scripts call each other through relative paths (`bin/...`) and expect the databases at `databases/...` relative to the working directory, which does not suit a Nextflow task directory. `data/bin.tar.gz` is a copy of upstream `bin/` in which the database paths have been changed to the absolute location inside the container (`/opt/copla/databases/...`), and `ani.rb` has been added. It is unpacked into every task directory, so the `copla.py` that runs is the one in this archive, not the copy cloned into the image.

### The container

The image `mcare/copla_v0.3` on Docker Hub is built from `container_build/Dockerfile`. It contains:

| Component | Version |
| --- | --- |
| COPLA | upstream `master`, cloned when the image was built (22 May 2024; the last upstream commit is from 30 June 2021) |
| Python (`copla` environment) | 3.9.0, with numpy 1.22.4, pandas 1.1.5 and graph-tool 2.35 |
| BLAST+ | 2.10.1 |
| Prodigal | 2.6.3 |
| HMMER | 3.3.1 |
| PlasmidFinder | 2.1.1 |
| Ruby | 2.7.2 (for `ani.rb` from the Enveomics collection) |
| MacSyFinder | 1.0.5, in its own Python 2 `macsyfinder` environment |
| COPLA databases | downloaded at build time by `bin/download_Copla_databases.sh` into `/opt/copla/databases` |

The image is about 1.5 GB to download and 6.5 GB once unpacked. `container_build/build.log` is the log from the last build.

To build your own copy, for example to refresh the databases:

```bash
docker build -t <your_dockerhub_user>/copla:<tag> container_build
docker push <your_dockerhub_user>/copla:<tag>
```

Then pass `--container1 <your_dockerhub_user>/copla:<tag>` when you run the pipeline.

## Requirements

- Nextflow 25.10.x (see [Nextflow version](#nextflow-version); 26.04 and later do not run this pipeline unchanged).
- Java 17 to 25, as required by Nextflow 25.10.
- Docker or Apptainer. A container profile is mandatory: without one the task fails because the tools and databases exist only in the image.
- About 7 GB of free disk space for the image, plus the Nextflow work directory.

## Setup

1. Clone this repository:

   ```bash
   git clone https://github.com/medmaca/nf-copla.git
   cd nf-copla
   ```

2. Pin Nextflow to 25.10.9 for this pipeline (details in [Nextflow version](#nextflow-version)):

   ```bash
   export NXF_VER=25.10.9
   nextflow -version
   ```

3. Prepare the container. With Docker, fetch the image in advance so the first run does not stall on a 1.5 GB download. With Apptainer, the first run downloads the image and converts it to a SIF file, which adds several minutes; point Nextflow's cache at a folder with room for it, and set the same variable on later runs so the conversion is reused:

   ```bash
   # Docker
   docker pull mcare/copla_v0.3

   # Apptainer
   export NXF_APPTAINER_CACHEDIR=/path/to/apptainer_cache
   ```

## Sample sheet

A CSV file with a header row and one row per plasmid. All eleven columns must be present, even when they are empty. The header names must match exactly; note that the order column is `order`, not `tax_order`.

| Column | Required | Passed to COPLA as | Notes |
| --- | --- | --- | --- |
| `name` | yes | output folder name | Unique per row, no spaces. Results go to `<outdir>/<name>_output/`. |
| `nucleotide` | yes | the query sequence | Absolute path to a FASTA file. A multi-FASTA (draft plasmid) is concatenated by COPLA and always treated as linear. |
| `amino_acid` | no | `-a` | Absolute path to the plasmid's protein FASTA (ORFeome). Leave empty to let COPLA predict ORFs with Prodigal. |
| `topology` | yes | `-t` | `circular` or `linear`. An empty cell fails the task, because COPLA rejects `-`. |
| `tax_kingdom` | no | `-k` | Host taxonomy, used to report host-range changes. |
| `tax_phylum` | no | `-p` | |
| `tax_class` | no | `-c` | |
| `order` | no | `-o` | |
| `tax_family` | no | `-f` | |
| `tax_genus` | no | `-g` | |
| `tax_species` | no | `-s` | May contain spaces. |

Paths must be absolute: a relative path fails with `Not a valid path value`. Avoid single quotes in the taxonomy columns, because the values are passed to COPLA inside single quotes.

Example, using the two test plasmids from the COPLA repository:

```text
name,nucleotide,amino_acid,topology,tax_kingdom,tax_phylum,tax_class,order,tax_family,tax_genus,tax_species
NZ_CP028167.1,/data/plasmids/NZ_CP028167.1.fna,,circular,,,,,,,
NZ_CP028329.1,/data/plasmids/NZ_CP028329.1.fna,/data/plasmids/NZ_CP028329.1.faa,circular,Bacteria,Firmicutes,Bacilli,Lactobacillales,Lactobacillaceae,Lactobacillus,Lactobacillus sp. D1501
```

## Running

### Locally with Docker

```bash
nextflow run /path/to/nf-copla \
    -profile docker \
    --sample_sheet /data/plasmids/sample_sheet.csv \
    --outdir /data/plasmids/copla_results
```

### Locally with Apptainer

```bash
nextflow run /path/to/nf-copla \
    -profile apptainer \
    --sample_sheet /data/plasmids/sample_sheet.csv \
    --outdir /data/plasmids/copla_results
```

### On a SLURM cluster

The `slurm` profile (`conf/slurm.config`) submits each task as a SLURM job. If your cluster charges jobs to an account, put it in the `USER_ACCOUNT` environment variable; leave it unset otherwise. Combine the profile with a container profile, usually `apptainer`:

```bash
export USER_ACCOUNT=<your_slurm_account>   # only if your cluster uses accounts
export NXF_VER=25.10.9

nextflow run /path/to/nf-copla \
    -profile slurm,apptainer \
    --sample_sheet /path/to/sample_sheet.csv \
    --outdir /path/to/copla_results
```

Run the Nextflow head process from a login shell, or inside its own long-running job, so that `module` and `apptainer` are available to the jobs it submits. Add `-resume` to continue a run without repeating finished tasks. Check the resources in `conf/slurm.config` (4 CPUs, 16 GB and 12 hours per task, at most 2,000 queued jobs) against your cluster's limits.

### On other schedulers (SGE, LSF, PBS)

Only SLURM has a ready-made profile. For another scheduler, write a small configuration file of your own. Nextflow supports most schedulers directly: see the list of [executors](https://www.nextflow.io/docs/latest/executor.html) and their names (`sge`, `lsf`, `pbspro`, `pbs`, `moab` and others).

1. Start from `conf/slurm.config` and change `executor` to your scheduler's name.
2. Keep the generic resource directives (`cpus`, `memory`, `time`, and `queue` if you need a specific queue). Nextflow translates them into the scheduler's own options, so only site-specific flags go in `clusterOptions`.
3. Add anything the scheduler needs that has no generic directive. For SGE this is the parallel environment (`penv`): without it a multi-CPU task is not given its slots. Ask your administrators, or list the environments with `qconf -spl`.
4. Keep the `executor` block (`queueSize`, `submitRateLimit`, `jobName`); those settings work for every scheduler.

An example for SGE, saved as `my_sge.config`:

```nextflow
process {
    executor = 'sge'
    penv = 'smp'                  // your site's parallel environment
    queue = 'all.q'               // optional
    cpus = 4
    memory = '16G'
    time = '12h'
    clusterOptions = '-V -P my_project'   // site-specific options
}

executor {
    queueSize = 200
    submitRateLimit = '10/1sec'
}
```

Use it without editing the pipeline by passing it with `-c`, alongside a container profile:

```bash
nextflow run /path/to/nf-copla -c my_sge.config -profile apptainer \
    --sample_sheet /path/to/sample_sheet.csv --outdir /path/to/copla_results
```

Alternatively, save it as `conf/sge.config` and add `sge { includeConfig 'conf/sge.config' }` to the `profiles` block in `nextflow.config`, then use `-profile sge,apptainer`. Keep the `profiles` block last in `nextflow.config`, because settings written after it override the profiles.

Before a real run, check the merged settings with `nextflow config /path/to/nf-copla -c my_sge.config -profile apptainer`. After the first job is submitted, look at the scheduler directives at the top of its `.command.run` in the work directory. The [nf-core/configs](https://github.com/nf-core/configs) repository has configurations for many institutional clusters; their `process` and `executor` settings are a useful starting point.

If your cluster has Singularity rather than Apptainer, add `singularity.enabled = true` and `singularity.autoMounts = true` to your configuration file instead of using `-profile apptainer`.

## Parameters

| Parameter | Default | Description |
| --- | --- | --- |
| `--sample_sheet` | none (required) | Path to the sample sheet CSV. |
| `--outdir` | none (required) | Folder the results are copied into. |
| `--container1` | `mcare/copla_v0.3` | Image with COPLA, its tools and its databases. |
| `--copla_refgraph` | `Copla_RS84/RS84f_sHSBM.pickle` | Reference graph, relative to `/opt/copla/databases` in the image. |
| `--copla_reflist` | `Copla_RS84/CoplaDB.fofn` | List of reference sequences, relative to `/opt/copla/databases` in the image. |
| `--copla_bin_file` | `<pipeline>/data/bin.tar.gz` | Archive of COPLA scripts unpacked into each task. |

`nextflow_schema.json` describes these parameters but is not enforced: the pipeline does not load the nf-schema plugin, so a misspelt parameter is silently ignored. A missing `--sample_sheet` or `--outdir` stops the run before any task starts, but with unhelpful messages: ``Missing `fromPath` parameter`` for the sample sheet, and ``A process input channel evaluates to null -- Invalid declaration `val out_folder` `` for the output folder.

## Profiles

| Profile | Effect |
| --- | --- |
| `docker` | Runs tasks in Docker. |
| `apptainer` | Runs tasks in Apptainer, with automatic bind mounts. |
| `slurm` | Submits tasks to SLURM with 4 CPUs, 16 GB and 12 hours each, charged to `$USER_ACCOUNT` when it is set. |

## Outputs

For each sample sheet row there is one folder in `--outdir`. The file names inside it are based on the input FASTA's file name, not the `name` column:

```text
<outdir>/
└── <name>_output/
    ├── <fasta>.ptu_prediction.tsv     # predicted PTU, host range, score and notes
    ├── <fasta>.related_plasmids.tsv   # reference plasmids used for the score
    ├── <fasta>.ani.tsv                # ANI between the query and reference plasmids
    ├── <fasta>.qry_info.tsv           # size, MOB, MPF, replicon and AMR typing
    ├── <fasta>.sHSBM.tsv              # cluster membership after re-clustering
    ├── <fasta>.faa                    # Prodigal ORFeome (only when amino_acid was empty)
    ├── <fasta>                        # copy of the query sequence
    ├── <fasta>_amr/                   # CARD BLASTn results
    ├── <fasta>_conjscan/              # MacSyFinder (CONJScan) results
    ├── <fasta>_mobscan/               # MOBscan hmmscan results
    └── <fasta>_pfinder/               # PlasmidFinder results
```

The meaning of each of the main files is described in the [upstream README](https://github.com/santirdnd/COPLA#copla-output).

The pipeline was checked on 23 November 2026 with the two COPLA test plasmids, using Nextflow 25.10.9 and Docker. Both predictions matched the expected output shipped with COPLA (PTU-X4 for NZ_CP028167.1, PTU-Lab26 for NZ_CP028329.1). The two plasmids took about 20 minutes, run side by side on a workstation. The `apptainer` profile gave the same prediction for NZ_CP028167.1 (Apptainer 1.3.2, with image conversion included in its 18-minute run). The `slurm` profile was not run on a cluster; its generated job directives were checked with a stand-in `sbatch`.

## Nextflow version

This pipeline was written in July 2024 for Nextflow's original (legacy) DSL2 parser. Nextflow 26.04 made the stricter "strict syntax" parser the default, and `main.nf` does not compile under it:

```text
Error main.nf:27:27: Unexpected input: ','
│  27 |         meta.replaceAll((k,v) -> (v == '')? '-': v)
```

These results are from before the version check below was added:

| Nextflow version | Result |
| --- | --- |
| 25.10.9 (latest 25.10 release) | Runs; results match COPLA's expected output. |
| 26.10.5 | Fails to compile with the strict parser (the default). |
| 26.10.5 with `NXF_SYNTAX_PARSER=v1` | Runs with the legacy parser; predictions identical to 25.10.9. |

**The newest release line that runs this pipeline unchanged is 25.10.x.** Two things keep runs on it:

1. The pipeline refuses incompatible versions. `nextflow.config` contains:

   ```nextflow
   manifest {
       nextflowVersion = '!<26.04.0'
   }
   ```

   The leading `!` makes this a hard error rather than a warning. Tested: Nextflow 26.10.5 stops at once with `Nextflow version 26.10.5 does not match version required by pipeline: <26.04.0`, instead of a compilation error, and 25.10.9 starts normally.

2. You choose the version with `NXF_VER`, in your shell or job script. The Nextflow launcher downloads and uses that version, whatever version is installed:

   ```bash
   export NXF_VER=25.10.9
   ```

   Older releases stay available for download. The Nextflow 27.04 documentation (27.04 was not yet released when this was written) says its launcher can only start versions from 24.07.0-edge onwards this way, which still includes 25.10.9.

Nextflow 26.x can also run the pipeline with the legacy parser re-enabled (`NXF_SYNTAX_PARSER=v1`), but the manifest check above blocks 26.x, so that route needs the `manifest` block removed. The Nextflow documentation says the legacy parser will be removed in a future release.

The long-term fix is to update the code to the strict syntax. Two changes are needed so far:

- In `main.nf`, the Java-style lambda must become a Groovy closure: `meta.replaceAll { k, v -> v == '' ? '-' : v }`. With this change `nextflow lint` reports no errors.
- In `modules/general/main.nf`, `publishDir "$out_folder"` refers to a task input, which fails at run time under the strict parser with `No such variable: out_folder`. Writing it as a closure, `publishDir { out_folder }`, works. Declaring `run_command` and `database_prefix` with `def` is also advisable.

Both were checked separately on Nextflow 26.10.5, but the patched pipeline has not yet been run end to end, so there may be further changes.

## Known limitations

- A sample that fails stops the whole run (Nextflow's default error strategy). Check `topology` and the file paths in the sample sheet before a large run.
- COPLA's re-clustering step is not seeded, so `<fasta>.sHSBM.tsv` (the re-clustered reference network) differs between runs: in the tests above, about 310 of its 9,895 reference plasmids changed label between two runs. The query's prediction, score, ANI and related-plasmid tables were identical, but a borderline query could in principle change. Do not expect byte-identical results from a re-run.
- COPLA hard-codes `hmmscan --cpu 9`, while the `slurm` profile requests 4 CPUs per task, so the hmmscan step can use more CPUs than the job asked for.
- The `process_long` label on `RUN_COPLA` is not used by any configuration.
- The databases are those downloaded when the image was built in May 2024. Upstream COPLA, including its RefSeq84 reference set, has not been updated since June 2021.

## Citation

If you use this pipeline, cite COPLA and the PTU framework it is built on:

1. Redondo-Salvo S, Bartomeus-Peñalver R, Vielva L, Tagg KA, Webb HE, Fernández-López R, de la Cruz F. COPLA, a taxonomic classifier of plasmids. *BMC Bioinformatics* 22, 390 (2021). [doi:10.1186/s12859-021-04299-x](https://doi.org/10.1186/s12859-021-04299-x)
2. Redondo-Salvo S, Fernández-López R, Ruiz R, Vielva L, de Toro M, Rocha EPC, Garcillán-Barcia MP, de la Cruz F. Pathways for horizontal gene transfer in bacteria revealed by a global map of their plasmids. *Nature Communications* 11, 3602 (2020). [doi:10.1038/s41467-020-17278-2](https://doi.org/10.1038/s41467-020-17278-2)

The tools inside the container (BLAST+, Prodigal, HMMER, PlasmidFinder, MacSyFinder, graph-tool, the Enveomics `ani.rb` script and the MOBscan, CONJScan, PlasmidFinder and CARD databases) should also be cited where your journal expects it; see the upstream README for details.
