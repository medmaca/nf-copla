# https://hub.docker.com/r/condaforge/mambaforge/tags
FROM condaforge/mambaforge:24.3.0-0
# FROM condaforge/mambaforge:22.9.0-2

LABEL image.author.name "Matthew Care"
LABEL image.author.email "matthew.care@gmail.com"

# Install required linux software
ARG DEBIAN_FRONTEND=noninteractive
ENV TZ=Europe/London

USER root
RUN apt-get -y update
RUN apt-get -y install --fix-missing
RUN apt-get install -y \
    procps \
    wget \
    curl \
    zip \
    unzip \
    libgtk-3-0 \
    git


ENV PROJECT_ROOT_DIRECTORY=/opt/copla
RUN git clone https://github.com/santirdnd/COPLA ${PROJECT_ROOT_DIRECTORY}
WORKDIR $PROJECT_ROOT_DIRECTORY

# Install python
COPY --chown=$MAMBA_USER:$MAMBA_USER copla.environment.yml /tmp/copla.environment.yml
RUN mamba env create -y -n copla -f /tmp/copla.environment.yml && \
    mamba clean --all --yes

# Install python 2 environment
RUN mamba env create -y -n macsyfinder -f macsyfinder.environment.yml && \
    mamba clean --all --yes


# Activate conda using .bash_profile -- for Docker
# This will only activate in non-interative sessions, e.g. when being run via
# Nextflow
RUN echo "conda activate copla" >> ~/.bash_profile
ENV BASH_ENV=".bash_profile"

# Add the startup script to the container -- for Apptainer
COPY startup.sh /opt/startup.sh
RUN chmod +x /opt/startup.sh

# Now build MacSyFinder
WORKDIR $CONDA_DIR/envs/macsyfinder

SHELL ["mamba", "run", "-n", "macsyfinder", "/bin/bash", "-c"]

RUN wget https://github.com/gem-pasteur/macsyfinder/archive/macsyfinder-1.0.5.tar.gz && \
    tar zxf macsyfinder-1.0.5.tar.gz && \
    wget https://github.com/gem-pasteur/macsyview/archive/macsyview-1.0.1.tar.gz && \
    tar zxf macsyview-1.0.1.tar.gz && \ 
    mv macsyfinder-macsyfinder-1.0.5 src && \ 
    mv macsyview-macsyview-1.0.1 src/macsyview

WORKDIR $CONDA_DIR/envs/macsyfinder/src


RUN python setup.py build && \
    python setup.py test -vv && \
    python setup.py install --prefix=$CONDA_DIR


# Install ANI and databases
WORKDIR $PROJECT_ROOT_DIRECTORY

SHELL ["mamba", "run", "-n", "copla", "/bin/bash", "-c"]
RUN wget https://github.com/lmrodriguezr/enveomics/raw/master/Scripts/ani.rb && \
    chmod +x ani.rb && \
    mv ani.rb bin && \
    bin/download_Copla_databases.sh

# Add to PATH
ENV PATH="${PATH}:/opt/conda/bin/"
ENV PATH="${PATH}:/opt/copla/bin"
ENV MACSY_HOME=/opt/conda/envs/macsyfinder/src


# Set up basic home structure
WORKDIR /opt/copla
ENV HOME=/opt


# To activate correct environment
# For Docker?
# ENTRYPOINT ["/opt/startup.sh"]

# For Apptainer?
# CMD ["/opt/startup.sh"]