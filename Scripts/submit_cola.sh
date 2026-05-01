#!/bin/bash
# Step 3: Submit the SLURM array job for COLA simulations.
# Run from the base directory (the one containing .pipeline_root, Input/, Scripts/, Code/, and Quijote/).
set -euo pipefail

if [[ ! -f .pipeline_root ]]; then
    echo "ERROR: .pipeline_root not found. Run this script from the base directory."
    exit 1
fi

BASE_DIR=$(realpath "$(pwd)")
BINARY="${BASE_DIR}/Code/LPICOLA/L-PICOLA"
SIM_LIST="${BASE_DIR}/Input/sim_nums.txt"
QUIJOTE_DIR="${BASE_DIR}/Quijote"
SLURM_SCRIPT="${BASE_DIR}/Scripts/cola.slurm"

if [[ ! -x "${BINARY}" ]]; then
    echo "ERROR: L-PICOLA binary not found or not executable: ${BINARY}"
    echo "Run Scripts/install_lpicola.sh first."
    exit 1
fi

if [[ ! -d "${QUIJOTE_DIR}" ]]; then
    echo "ERROR: Quijote directory not found: ${QUIJOTE_DIR}"
    echo "Run Scripts/download_quijote.sh first."
    exit 1
fi

NUM_SIMS_DL=$(find "${QUIJOTE_DIR}" -mindepth 1 -maxdepth 1 -type d | wc -l)
if [[ "${NUM_SIMS_DL}" -eq 0 ]]; then
    echo "ERROR: Quijote directory exists but contains no simulation subdirectories."
    echo "Run Scripts/download_quijote.sh first."
    exit 1
fi

if [[ ! -f "${SIM_LIST}" ]]; then
    echo "ERROR: Simulation list not found: ${SIM_LIST}"
    exit 1
fi

N=$(grep -c '[^[:space:]]' "${SIM_LIST}")
if [[ "${N}" -eq 0 ]]; then
    echo "ERROR: ${SIM_LIST} is empty."
    exit 1
fi

mkdir -p "${BASE_DIR}/logs"

echo "Submitting SLURM array job:"
echo "  Script:       ${SLURM_SCRIPT}"
echo "  Array range:  0-$((N-1))  (${N} tasks)"
echo "  Binary:       ${BINARY}"
echo "  Quijote sims: ${NUM_SIMS_DL} directories found"
echo ""

JOB_OUTPUT=$(sbatch --array=0-$((N-1)) "${SLURM_SCRIPT}")
echo "${JOB_OUTPUT}"

JOB_ID=$(echo "${JOB_OUTPUT}" | awk '{print $NF}')
echo ""
echo "Job ID:  ${JOB_ID}"
echo "Monitor: squeue -j ${JOB_ID}"
echo "Logs:    ${BASE_DIR}/logs/"
