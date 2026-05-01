#!/bin/bash
#SBATCH --partition=p.exclusive
#SBATCH --mem=50GB
#SBATCH --output=logs/cola_%A_%a.out
#SBATCH --nodes=1
#SBATCH --ntasks-per-node=8
#SBATCH --cpus-per-task=1
#SBATCH --time=0-04:00:00
# NOTE: --array is intentionally absent; it is set dynamically by submit_cola.sh

# NOTE: Adapt these module names to match your cluster's module system.
module purge
module load gcc openmpi fftw-mpi gsl

FFTW="${FFTW3_ROOT:-${FFTW3_HOME}}"
GSL="${GSL_ROOT:-${GSL_HOME}}"
export LD_LIBRARY_PATH="${LD_LIBRARY_PATH}:${FFTW}/lib:${GSL}/lib"

sim_base=$(pwd)

cola="${sim_base}/Code/LPICOLA/L-PICOLA"
if [[ ! -x "${cola}" ]]; then
    echo "ERROR: L-PICOLA binary not found: ${cola}"
    exit 1
fi

SIM_LIST="${sim_base}/Input/sim_nums.txt"
sim_num=$(sed -n "$((SLURM_ARRAY_TASK_ID + 1))p" "${SIM_LIST}")
if [[ -z "${sim_num}" ]]; then
    echo "ERROR: No simulation number found for array index ${SLURM_ARRAY_TASK_ID}"
    exit 1
fi

PARAM_FILE="${sim_base}/Quijote/${sim_num}/ICs/2LPT.param"
if [[ ! -f "${PARAM_FILE}" ]]; then
    echo "ERROR: 2LPT parameter file not found: ${PARAM_FILE}"
    exit 1
fi
seed=$(grep '^Seed' "${PARAM_FILE}" | awk '{print $2}')
if [[ -z "${seed}" ]]; then
    echo "ERROR: Could not extract Seed from ${PARAM_FILE}"
    exit 1
fi

echo "Running sim_num = ${sim_num}  (array task ${SLURM_ARRAY_TASK_ID}, seed = ${seed})"

mkdir -p "COLA/${sim_num}"
cd "COLA/${sim_num}"

sed -E \
    -e "s|^Seed[[:space:]]*%[[:space:]]*(Seed for IC-generator).*|Seed                   ${seed} % \1|" \
    "${sim_base}/Input/cola_params.txt" > cola_params.txt

cp "${sim_base}/Input/CAMB_matterpow_0.dat" .
cp "${sim_base}/Input/snap_redshifts.txt"   .

echo "Begin $(date)"
srun -u "${cola}" cola_params.txt
echo "End   $(date)"
