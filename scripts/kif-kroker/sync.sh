#!/usr/bin/bash
#set -x

# Usage :
# sync.sh -m mode(pull / push) -r remote(ip or url) -L local_folder -F remote_folder [--dry-run] [-h / --help]
#
function usage()
{
        echo "Usage:"
        echo "sync.sh -m mode(pull / push) -d directory [--dry-run] [-h / --help]"
}

function pull_sync()
{
        pull_opts="-avvz"
        echo "SOURCE >>>>>>> DESTINATION" >> ${RAPPORT}
        echo "${REMOTE} >>>>>>> ${LOCAL}" >> ${RAPPORT}
        rsync ${pull_opts} -e "sshpass -p ${REMOTE_PASSWORD} ssh -p ${REMOTE_PORT}" ${REMOTE_USER}@${REMOTE}:${REMOTE_ROOT_PATH}/${REMOTE_FOLDER}/ ${LOCAL_ROOT_PATH}/${LOCAL_FOLDER}/ --delete-after --no-p ${SYNC_IGNORE} --itemize-changes ${dry_run} > ${LOG}
}

function push_sync()
{
        push_opts="-avvz"
        echo "SOURCE >>>>>>> DESTINATION" >> ${RAPPORT}
        echo "${LOCAL} >>>>>>> ${REMOTE}" >> ${RAPPORT}
        rsync ${push_opts} -e "sshpass -p ${REMOTE_PASSWORD} ssh -p ${REMOTE_PORT}" ${LOCAL_ROOT_PATH}/${LOCAL_FOLDER}/ ${REMOTE_USER}@${REMOTE}:${REMOTE_ROOT_PATH}/${REMOTE_FOLDER}/ --no-p ${SYNC_IGNORE} --itemize-changes ${dry_run} > ${LOG}
}

#function analyze_results()
#{
#       nb_add=$(cat ${LOG_DR} | grep -v uptodate | grep -v protecting | grep -v deleting | grep -v "\[sender\] hiding" | awk 'NR>4' | head -n -4 | grep -v -E '/$' | wc -l)
#       nb_del=$(cat ${LOG_DR} | grep -v uptodate | grep -v protecting | grep -v '/$'i | grep deleting | grep -v "deleting in ." | wc -l)
#       echo "" >> ${RAPPORT}
#       echo "+-----------------+----------------|" >> ${RAPPORT}
#       echo "|                 |                |" >> ${RAPPORT}
#       echo "| Ajouts / Modifs |  Suppressions  |" >> ${RAPPORT}
#       echo "|                 |                |" >> ${RAPPORT}
#       echo "+-----------------+----------------|" >> ${RAPPORT}
#       echo "|                 |                |" >> ${RAPPORT}
#       echo "|     ${nb_add}       |      ${nb_del}      |" >> ${RAPPORT}
#       echo "|                 |                |" >> ${RAPPORT}
#       echo "+-----------------+----------------|" >> ${RAPPORT}
#       echo "" >> ${RAPPORT}
#       echo "<------------ AJOUTS / MODIFICATIONS ------------->" >> ${RAPPORT}
#       cat ${LOG_DR} | grep -v uptodate | grep -v protecting | grep -v deleting | grep -v "\[sender\] hiding" | awk 'NR>4' | head -n -4 | grep -v -E '/$' >> ${RAPPORT}
#    echo "<------------      SUPPRESSIONS      ------------->" >> ${RAPPORT}
#    cat ${LOG_DR} | grep -v uptodate | grep -v protecting | grep -v '/$'i | grep deleting | grep -v "deleting in ." >> ${RAPPORT}
#}

function analyze_results()
{
        # Display count of non-updated files
        count_not_updated=$(cat ${LOG} | jc --rsync | jq -r '.[].files[] | select(.update_type == "not updated") | .update_type' | wc -l)
        echo "not updated = ${count_not_updated}" >> ${RAPPORT}
        # Display only updated files
        cat ${LOG} | jc --rsync | jq -r '.[].files[] | select(.update_type != "not updated") | .update_type' | sort | uniq > ${TMP_RAPPORT}

        if [ $(cat ${TMP_RAPPORT} | wc -l) -eq 0 ] ; then
                echo "NO FILES UPDATED!" >> ${RAPPORT}
        fi
        # Loop on all update status (so that we have a dynamic list on update status only seen)
        while read LINE;do
                # count numbers of status
                count_update_status=$(cat ${LOG} | jc --rsync | jq --arg update "${LINE}" -r '[.[].files[] | select(.update_type == $update) | {filename: .filename}]'|jq -r '.[] | to_entries | map( .value) | @csv' |wc -l)
                echo "${LINE} = ${count_update_status}" >> ${RAPPORT}
        done < ${TMP_RAPPORT}

        # Count deleted files
        count_deleted=$(cat ${LOG} | grep -E "\*deleting" | wc -l)
        echo "deleted = ${count_deleted}" >> ${RAPPORT}

        while read LINE;do
                echo "=============== $LINE ==========" >> ${RAPPORT}
                cat ${LOG} | jc --rsync | jq --arg update "${LINE}" -r '[.[].files[] | select(.update_type == $update) | {checksum: (if .checksum_or_value_different == true then "X" else "-" end), size: (if .size_different == true then "X" else "-" end), modification_time: (if .modification_time_different == true then "X"
else "-" end), permission: (if .permissions_different == true then "X" else "-" end), owner: (if .owner_different == true then "X" else "-" end), group: (if .group_different == true then "X" else "-" end), acl: (if .acl_different == true then "X" else "-" end), extended_attribute: (if .extended_attribute_different == true
then"X" else "-" end),filename: .filename}]'|jq -r '.[] | to_entries | map( .value) | @csv' | sed 's/"//g' > ${TMP_RAPPORT2}
                echo "C = checksum           modified" >> ${RAPPORT}
                echo "S = size               modified" >> ${RAPPORT}
                echo "M = modification time  modified" >> ${RAPPORT}
                echo "P = permissions        modified" >> ${RAPPORT}
                echo "O = owner              modified" >> ${RAPPORT}
                echo "G = group              modified" >> ${RAPPORT}
                echo "A = ACL                modified" >> ${RAPPORT}
                echo "X = extended attribute modified" >> ${RAPPORT}
                echo "|------------------------------------------------------------------------------------------------------------" >> ${RAPPORT}
                echo "| C | S | M | P | O | G | A | X | FILE" >> ${RAPPORT}
                echo "|===|===|===|===|===|===|===|===|============================================================================" >> ${RAPPORT}
                while IFS="," read -r col1 col2 col3 col4 col5 col6 col7 col8 col9;do
                        echo "| ${col1} | ${col2} | ${col3} | ${col4} | ${col5} | ${col6} | ${col7} | ${col8} | ${col9}" >> ${RAPPORT}
                done < ${TMP_RAPPORT2}
                echo "|------------------------------------------------------------------------------------------------------------" >> ${RAPPORT}
        done < ${TMP_RAPPORT}

        if [ ${count_deleted} -eq 0 ]; then
                echo "NO FILES DELETED!" >> ${RAPPORT}
        else
                echo "=============== deleted ===============" >> ${RAPPORT}
                cat ${LOG} | grep -E "\*deleting" | sed 's@\*deleting[[:space:]]*\(.*\)@\1@g' >> ${RAPPORT}
        fi
}

# MAIN #

OPTS=$(getopt -o m:d:h --long dry-run,help -n 'sync.sh' -- "$@")
if [ $? -ne 0 ] ; then
        echo "ERROR in options analysis!" >&2
        usage
        exit 1
fi

eval set -- "$OPTS"

HELP=false
DRYRUN=false
MODE=""
DIRECTORY=""

while true;do
        case "$1" in
                -h | --help)
                        HELP=true
                        shift
                        ;;
                --dry-run)
                        DRYRUN=true
                        shift
                        ;;
                -m)
                        MODE="$2"
                        shift 2
                        ;;
                -d)
                        DIRECTORY="$2"
                        shift 2
                        ;;
                --)
                        shift
                        break
                        ;;
                *)
                        echo "ERROR in parsing arguments!"
                        usage
                        exit 1
                        ;;
        esac
done

if [ "$HELP" = true ] ; then
        usage
        exit 0
fi

if [[ ! -f $HOME/sync_env_${DIRECTORY} ]] ; then
        echo "ERROR in sourcing the file $HOME/sync_env_${DIRECTORY}: NOT FOUND!"
        exit 2
fi

source $HOME/sync_env_${DIRECTORY}

SYNC_IGNORE=""

if [[ -f ${LOCAL_ROOT_PATH}/${LOCAL_FOLDER}/.syncignore ]] ; then
        for i in $(cat ${LOCAL_ROOT_PATH}/${LOCAL_FOLDER}/.syncignore) ; do
                SYNC_IGNORE=${SYNC_IGNORE}" --exclude=${i}"
        done
fi

LOG_DR="$HOME/synclog/$(date +%Y%m%d-%H%M%S)-${LOCAL_FOLDER}-${MODE}-dryrun.log"
LOG_RUN="$HOME/synclog/$(date +%Y%m%d-%H%M%S)-${LOCAL_FOLDER}-${MODE}-run.log"
RAPPORT="$HOME/synclog/$(date +%Y%m%d-%H%M%S)-${LOCAL_FOLDER}-${MODE}-rapport.log"
TMP_RAPPORT="/tmp/$(date +%Y%m%d-%H%M%S)-${LOCAL_FOLDER}-${MODE}-rapport.tmp"
TMP_RAPPORT2="/tmp/$(date +%Y%m%d-%H%M%S)-${LOCAL_FOLDER}-${MODE}-rapport2.tmp"

if [[ "${DRYRUN}" = true ]] ; then
        dry_run="--dry-run"
        LOG=${LOG_DR}
else
        dry_run=""
        LOG=${LOG_RUN}
fi

echo "$(date +%Y/%m/%d-%H:%M:%S) <==> BEGIN script sync.sh" > ${RAPPORT}
if [[ "${DRYRUN}" = true ]]; then
        echo "!! DRY RUN ACTIVATED !!" >> ${RAPPORT}
fi

if [[ "${MODE}" == "pull" ]] ; then
        pull_sync
elif [[ "${MODE}" == "push" ]] ; then
        push_sync
else
        echo "ERROR: the mode can be one of ['pull', 'push'] ; value read: ${MODE}"
        usage
fi

analyze_results

echo "$(date +%Y/%m/%d-%H:%M:%S) <==> END script sync.sh" >> ${RAPPORT}

sed -i '/.*sshpass.*/d' ${LOG}

rm ${TMP_RAPPORT}
rm -f ${TMP_RAPPORT2}
