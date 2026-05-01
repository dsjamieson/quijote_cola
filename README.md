# COLA Simulation Pipeline

Runs COLA approximation simulations matched to a set of downloaded Quijote N-body
simulations.  The pipeline has three sequential steps, each its own script.  All
scripts must be run from the **base directory** — the directory that contains
`.pipeline_root`, `Input/`, and `Scripts/`.

---

## Prerequisites

### 1. Cluster modules

The following libraries must be available as environment modules and loaded before
running any script:

| Library | Minimum version | Notes |
|---------|-----------------|-------|
| GCC | any modern | C compiler toolchain |
| OpenMPI | — | MPI implementation; must match how FFTW was built |
| FFTW3 (MPI-enabled) | 3.x | Must include `libfftw3_mpi`; module typically exposes `FFTW3_ROOT` or `FFTW3_HOME` |
| GSL | — | Module must expose `GSL_ROOT` or `GSL_HOME` |

Load these before running any script, for example:

```bash
module load gcc openmpi fftw3-mpi gsl
```

The exact module names vary by cluster.  The scripts read `FFTW3_ROOT`/`FFTW3_HOME`
and `GSL_ROOT`/`GSL_HOME` from the environment; if your modules do not set these
variables, export them manually before running:

```bash
export FFTW3_ROOT=/path/to/fftw3
export GSL_ROOT=/path/to/gsl
```

### 2. Globus Connect Personal

Globus Connect Personal (GCP) creates a local Globus endpoint on the cluster node
so that data can be transferred to it.  It provides the `globusconnectpersonal`
binary used by `download_quijote.sh`.

- Download and install from: https://www.globus.org/globus-connect-personal
- After installation, run the setup once to register the endpoint with Globus:

```bash
globusconnectpersonal -setup
```

This will print a URL; open it in a browser, authenticate, and give the endpoint a
name.  The endpoint only needs to be set up once per machine.

### 3. Globus CLI

The `globus` command-line tool (separate from GCP) is used to submit and monitor
transfers.  It is a Python package:

```bash
pip install globus-cli
```

After installation, authenticate once:

```bash
globus login
```

Follow the browser prompt.  The session credential is cached and reused by
subsequent runs.

### 4. Git

Required by `install_lpicola.sh` to clone the L-PICOLA source.  Available on most
clusters; verify with `git --version`.

### 5. SLURM

`submit_cola.sh` calls `sbatch`.  The cluster must use SLURM as its job scheduler.

---

## Cloning the repository

```bash
git clone https://github.com/dsjamieson/quijote_cola.git
cd quijote_cola
```

All subsequent commands are run from this directory.

---

## Step 1 — Install L-PICOLA

```bash
bash Scripts/install_lpicola.sh
```

Clones L-PICOLA from GitHub into `Code/LPICOLA/` and compiles it using the FFTW
and GSL paths from your environment.  The compiled binary is placed at
`Code/LPICOLA/L-PICOLA`.

If the source has already been cloned (e.g., you are recompiling after a module
change), the clone step is skipped and only `make clean && make` is re-run.

---

## Step 2 — Download Quijote snapshots

```bash
bash Scripts/download_quijote.sh
```

Transfers the Quijote fiducial simulation snapshots listed in `Input/sim_nums.txt`
from the Globus endpoint `e0eae0aa-5bca-11ea-9683-0e56c063f437` to `Quijote/`
in the base directory.

The script starts Globus Connect Personal if it is not already running, submits one
transfer task per simulation, and polls each task until it succeeds or fails.  Task
IDs are saved to `globus_tasks_<timestamp>.txt` in the base directory for reference.
If any transfer fails the script exits nonzero and lists the affected simulations.

GCP is stopped at the end only if this script started it.

---

## Step 3 — Submit COLA array job

```bash
bash Scripts/submit_cola.sh
```

Checks that the L-PICOLA binary and Quijote data are present, then submits a SLURM
array job — one task per simulation in `Input/sim_nums.txt`.  Logs are written to
`logs/cola_<jobid>_<taskid>.out`.

Each array task:
1. Reads the random seed from `Quijote/<sim_num>/ICs/2LPT.param`
2. Injects the seed into `Input/cola_params.txt` and writes a per-simulation copy
3. Runs L-PICOLA; output snapshots go to `COLA/<sim_num>/`

---

## Matching particle IDs between Quijote and COLA outputs

The Quijote initial conditions were generated using `dummy_glass_dmonly_64.dat` as
the glass file, which causes the particle IDs in the Quijote snapshots to be in a
non-row-major order.  L-PICOLA assigns particle IDs in row-major order by
construction, so the ID spaces of the two catalogues do not correspond directly.

`Input/particle_ids_0.npy` through `Input/particle_ids_7.npy` together form a
precomputed index array that bridges the two orderings.  Reconstruct the full
array in Python before use:

```python
import numpy as np
particle_ids = np.concatenate([
    np.load(f'Input/particle_ids_{i}.npy') for i in range(8)
])
```

To match a Quijote particle to its L-PICOLA counterpart:

1. Sort the Quijote snapshot by particle ID (ascending).
2. Reassign each particle's ID using the corresponding entry in `particle_ids`
   (i.e. the particle at sorted position `i` receives ID `particle_ids[i]`).

After this remapping the Quijote particle IDs align with the L-PICOLA particle IDs
and the two catalogues can be cross-matched directly.

---

## Cluster-specific edits

### `Scripts/cola.slurm` — items to adapt

| Directive / variable | What it does | How to adapt |
|---|---|---|
| `module load gcc openmpi fftw-mpi gsl` | Loads runtime libraries inside the job | Change module names to match your cluster; the FFTW module name in particular often differs (`fftw-mpi`, `fftw3-mpi`, `fftw/3.x-mpi`, etc.) |
| `#SBATCH --partition=p.exclusive` | Selects the compute partition | Change to a partition available on your cluster |
| `#SBATCH --mem=50GB` | Memory per node | Adjust if the partition has different limits |
| `#SBATCH --ntasks-per-node=8` | MPI ranks per node | Match to the number of cores per node you want to use |
| `#SBATCH --time=0-04:00:00` | Wall-time limit | Increase if simulations take longer on your hardware |

If your cluster's FFTW or GSL modules do not set `FFTW3_ROOT`/`FFTW3_HOME` or
`GSL_ROOT`/`GSL_HOME`, add explicit `export` lines in `cola.slurm` after the
`module load` block:

```bash
export FFTW3_ROOT=/path/to/fftw3
export GSL_ROOT=/path/to/gsl
```

### `Input/sim_nums.txt`

Contains one simulation number per line.  Edit this file to change which Quijote
fiducial simulations are downloaded and run.

---

## Running from the base directory

Every script checks for the presence of `.pipeline_root` in the current directory
and exits immediately with an error if it is not found.  Always `cd` into the
extracted base directory before running any script.
