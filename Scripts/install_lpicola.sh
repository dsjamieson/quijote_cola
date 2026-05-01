#!/bin/bash
# Step 1: Download and compile L-PICOLA.
# Run from the base directory (the one containing .pipeline_root, Input/, and Scripts/).
set -euo pipefail

if [[ ! -f .pipeline_root ]]; then
    echo "ERROR: .pipeline_root not found. Run this script from the base directory."
    exit 1
fi

FFTW="${FFTW3_ROOT:-${FFTW3_HOME:?ERROR: Neither FFTW3_ROOT nor FFTW3_HOME is set. Load the fftw3-mpi module first.}}"
GSL="${GSL_ROOT:-${GSL_HOME:?ERROR: Neither GSL_ROOT nor GSL_HOME is set. Load the gsl module first.}}"

echo "FFTW = $FFTW"
echo "GSL  = $GSL"

BASE_DIR=$(realpath "$(pwd)")
INSTALL_DIR="${BASE_DIR}/Code/LPICOLA"
COLA_SRC="https://github.com/cullanhowlett/l-picola.git"

if [[ -d "${INSTALL_DIR}/.git" ]]; then
    echo "L-PICOLA already cloned at ${INSTALL_DIR}; skipping clone."
else
    echo "Cloning L-PICOLA into ${INSTALL_DIR} ..."
    mkdir -p "${INSTALL_DIR}"
    git clone "${COLA_SRC}" "${INSTALL_DIR}"
fi

echo "Compiling L-PICOLA ..."
cd "${INSTALL_DIR}"
make clean
make -j8 \
    FFTW_INCL="-I${FFTW}/include" \
    FFTW_LIBS="-L${FFTW}/lib -lfftw3_mpi -lfftw3" \
    GSL_INCL="-I${GSL}/include" \
    GSL_LIBS="-L${GSL}/lib -lgsl -lgslcblas" \
    CC=mpicc

BINARY="${INSTALL_DIR}/L-PICOLA"
if [[ ! -x "${BINARY}" ]]; then
    echo "ERROR: Compilation finished but ${BINARY} was not found or is not executable."
    exit 1
fi

echo ""
echo "SUCCESS: L-PICOLA compiled."
echo "Binary: ${BINARY}"
