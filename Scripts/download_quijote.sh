#!/bin/bash
# Step 2: Transfer Quijote fiducial snapshots via Globus.
# Run from the base directory (the one containing .pipeline_root, Input/, and Scripts/).
set -euo pipefail

if [[ ! -f .pipeline_root ]]; then
    echo "ERROR: .pipeline_root not found. Run this script from the base directory."
    exit 1
fi

if ! command -v globusconnectpersonal >/dev/null 2>&1; then
    echo "ERROR: globusconnectpersonal not found in PATH."
    echo "Install Globus Connect Personal or load its module if available."
    exit 1
fi

BASE_DIR=$(realpath "$(pwd)")
SIM_LIST="${BASE_DIR}/Input/sim_nums.txt"
DST_BASE="${BASE_DIR}/Quijote"
SRC_ENDPOINT="e0eae0aa-5bca-11ea-9683-0e56c063f437"
SRC_BASE="/Snapshots/fiducial"

if [[ ! -f "${SIM_LIST}" ]]; then
    echo "ERROR: Simulation list not found: ${SIM_LIST}"
    exit 1
fi

echo "Working in base dir: ${BASE_DIR}"
echo "Simulation list:     ${SIM_LIST}"

STARTED_GLOBUS=0
if pgrep -f globusconnectpersonal >/dev/null; then
    echo "Globus Connect Personal is already running."
else
    echo "Starting Globus Connect Personal ..."
    globusconnectpersonal -start -restrict-paths "${BASE_DIR}" &
    STARTED_GLOBUS=1
    sleep 10
fi

DST_ENDPOINT=$(globus endpoint local-id)
echo "Local endpoint ID: ${DST_ENDPOINT}"

mkdir -p "${DST_BASE}"

RUN_ID=$(date +%Y%m%d_%H%M%S)
TASK_FILE="${BASE_DIR}/globus_tasks_${RUN_ID}.txt"
: > "${TASK_FILE}"
echo "Recording task IDs in: ${TASK_FILE}"

while read -r sim_num; do
    [[ -z "${sim_num}" ]] && continue

    SRC_PATH="${SRC_ENDPOINT}:${SRC_BASE}/${sim_num}/"
    DST_PATH="${DST_ENDPOINT}:${DST_BASE}/${sim_num}/"

    echo "Submitting transfer for sim ${sim_num} ..."

    TASK_ID=$(globus transfer \
        "${SRC_PATH}" \
        "${DST_PATH}" \
        --recursive \
        --label "quijote-${sim_num}" \
        --sync-level checksum \
        --format text | awk '/Task ID/ {print $3}')

    if [[ -z "${TASK_ID}" ]]; then
        echo "ERROR: Failed to get task ID for sim ${sim_num}. Aborting."
        [[ "${STARTED_GLOBUS}" -eq 1 ]] && globusconnectpersonal -stop
        exit 1
    fi

    echo "${sim_num} ${TASK_ID}" >> "${TASK_FILE}"
    echo "  sim ${sim_num}: task ID ${TASK_ID}"

done < "${SIM_LIST}"

echo ""
echo "Waiting for transfers to complete ..."
FAILED_SIMS=""

while read -r sim_num task_id; do
    [[ -z "${task_id}" ]] && continue

    echo "Monitoring sim ${sim_num} (task ${task_id}) ..."

    while true; do
        status=$(globus task show "${task_id}" \
            | awk -F: '/^Status:/ {gsub(/ /,"",$2); print $2}')

        echo "  sim ${sim_num}: ${status}"

        case "${status}" in
            SUCCEEDED)
                break
                ;;
            FAILED|CANCELED)
                echo "ERROR: Transfer for sim ${sim_num} ended with status ${status} (task ${task_id})"
                FAILED_SIMS="${FAILED_SIMS} ${sim_num}"
                break
                ;;
        esac

        sleep 20
    done

done < "${TASK_FILE}"

if [[ "${STARTED_GLOBUS}" -eq 1 ]]; then
    echo "Stopping Globus Connect Personal ..."
    globusconnectpersonal -stop
fi

if [[ -n "${FAILED_SIMS}" ]]; then
    echo ""
    echo "ERROR: The following sims failed to transfer:${FAILED_SIMS}"
    echo "Task log: ${TASK_FILE}"
    exit 1
fi

echo ""
echo "All transfers completed successfully."
echo "Task log: ${TASK_FILE}"
