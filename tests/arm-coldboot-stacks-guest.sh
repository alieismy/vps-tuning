#!/usr/bin/env bash
# 临时、只读进程取证；由独立早期 simple unit 启动，不是平台验收入口。
set -E -o pipefail
umask 077

MARK='[DVT-COLDBOOT-STACK]'
PROC_ROOT=/proc
LOG=/var/log/dvt-coldboot-stacks.log
ONCE=/var/log/dvt-coldboot-stacks.once
KALLSYMS_LOG=/var/log/dvt-coldboot-kallsyms.log
MODULES_LOG=/var/log/dvt-coldboot-modules.log
SERIAL=/dev/ttyAMA0
PERIOD=2
# 实测目标约 14–20 秒结束；首次发现已晚到，提前采样而不改变运行门禁。
# 首次参考后，为持续存活的相同进程保留长迟滞窗口的预算。
SAMPLE_AGES=(5 30 40 50 60 70)
UPTIME_LIMIT=240
SAMPLE_LIMIT=${#SAMPLE_AGES[@]}
SAMPLES=0
READ_ERRORS=0
LOG_OPEN=0
FINISHED=0
TRIGGERED=0
declare -A IDENTITIES=()
declare -A FIRST_SEEN_CENTISECONDS=()
TARGET_PIDS=()
TARGET_STARTS=()
TARGET_KINDS=()

log() {
  if [ "$LOG_OPEN" = 1 ]; then
    printf '%s %s\n' "$MARK" "$*" >&3 || printf '%s ERROR log_write_failed %s\n' "$MARK" "$*" >&2
  else
    printf '%s %s\n' "$MARK" "$*" >&2
  fi
}

read_error() {
  READ_ERRORS=$((READ_ERRORS + 1))
  log "ERROR read=$1${2:+ detail=$2}"
}

read_uptime() {
  local _ignored seconds fraction
  if ! IFS=' ' read -r UPTIME _ignored <"$PROC_ROOT/uptime"; then
    read_error uptime
    return 1
  fi
  if [[ ! "$UPTIME" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
    read_error uptime invalid_value
    return 1
  fi
  seconds=${UPTIME%%.*}
  fraction=0
  if [[ "$UPTIME" = *.* ]]; then fraction=${UPTIME#*.}; fi
  fraction="${fraction}00"; fraction=${fraction:0:2}
  UPTIME_SECONDS=$((10#$seconds))
  UPTIME_CENTISECONDS=$((UPTIME_SECONDS * 100 + 10#$fraction))
}

read_stat_identity() {
  local directory="$1" line rest
  local -a fields=()
  if ! IFS= read -r line <"$directory/stat"; then
    read_error "$directory/stat"
    return 1
  fi
  rest=${line##*) }
  IFS=' ' read -r -a fields <<<"$rest"
  PROC_STATE=${fields[0]:-}
  PROC_START=${fields[19]:-}
  if [ "$rest" = "$line" ] || [[ ! "$PROC_START" =~ ^[0-9]+$ ]]; then
    read_error "$directory/stat" invalid_starttime
    return 1
  fi
}

scan_targets() {
  local path directory pid comm kind _executable subcommand previous
  TARGET_PIDS=(); TARGET_STARTS=(); TARGET_KINDS=()
  for path in "$PROC_ROOT"/[0-9]*/comm; do
    [ -e "$path" ] || [ -L "$path" ] || continue
    directory=${path%/comm}; pid=${directory##*/}
    if ! IFS= read -r comm <"$path"; then
      read_error "$path"
      continue
    fi
    case "$comm" in
      modprobe) kind=modprobe ;;
      systemd-tmpfile | systemd-tmpfiles) kind=tmpfiles ;;
      systemd-sysuser | systemd-sysusers) kind=sysusers ;;
      udevadm)
        # 仅识别 argv[1]，不保存完整 cmdline、environ 或其他参数。
        if ! {
          IFS= read -r -d '' _executable
          IFS= read -r -d '' subcommand
        } <"$directory/cmdline"; then
          read_error "$directory/cmdline" first_two_arguments
          continue
        fi
        [ "$subcommand" = trigger ] || continue
        kind=udev-trigger
        ;;
      *) continue ;;
    esac
    read_stat_identity "$directory" || continue
    case "$PROC_STATE" in Z | X | x) continue ;; esac
    previous=${IDENTITIES[$pid]:-}
    if [ -n "$previous" ] && [ "$previous" != "$PROC_START" ]; then
      log "PID_REUSE pid=$pid previous_start_ticks=$previous current_start_ticks=$PROC_START"
    fi
    if [ "$previous" != "$PROC_START" ]; then
      read_uptime || continue
      FIRST_SEEN_CENTISECONDS[$pid]=$UPTIME_CENTISECONDS
      log "FIRST_SEEN pid=$pid start_ticks=$PROC_START kind=$kind uptime=$UPTIME age_basis=FIRST_OBSERVATION_ELAPSED"
    fi
    IDENTITIES[$pid]=$PROC_START
    TARGET_PIDS+=("$pid"); TARGET_STARTS+=("$PROC_START"); TARGET_KINDS+=("$kind")
  done
}

has_long_running_target() {
  local pid first age threshold=${SAMPLE_AGES[$SAMPLES]:-}
  [ -n "$threshold" ] || return 1
  read_uptime || return 1
  # 仅测相同 PID+starttime 从首次观察至今的时间，不推算真实进程年龄或 CLK_TCK。
  for pid in "${TARGET_PIDS[@]}"; do
    first=${FIRST_SEEN_CENTISECONDS[$pid]}
    age=$((UPTIME_CENTISECONDS - first))
    [ "$age" -lt "$((threshold * 100))" ] || return 0
  done
  return 1
}

budget_reason() {
  STOP_REASON=''
  if [ "$UPTIME_SECONDS" -ge "$UPTIME_LIMIT" ]; then
    STOP_REASON=UPTIME_LIMIT
  elif [ "$SAMPLES" -ge "$SAMPLE_LIMIT" ]; then
    STOP_REASON=SAMPLE_BUDGET
  fi
  [ -z "$STOP_REASON" ]
}

serial_mark() {
  if ! { printf '%s sample=%s uptime=%s pid=%s start_ticks=%s phase=stack-read event=read-begin file=%s\n' "$MARK" "$1" "$UPTIME" "$2" "$3" "$4" >>"$SERIAL"; } 2>/dev/null; then
    read_error serial marker_write_failed
  fi
}

bounded_read() {
  /usr/bin/timeout "${1}s" cat -- "$2"
}

observer_stat() {
  local line
  if IFS= read -r line <"$PROC_ROOT/$$/stat"; then
    log "OBSERVER_STAT phase=$1 uptime=$2 pid=$$ stat=$line"
  else
    read_error "$PROC_ROOT/$$/stat" observer_cpu
  fi
}

dump_file() {
  local rc end_uptime _ignored marked_sample=${2:-} marked_pid=${3:-} marked_start=${4:-}
  local -a lines=()
  if ! read_uptime || [ "$UPTIME_SECONDS" -ge "$UPTIME_LIMIT" ]; then
    log "FILE skipped=$1 reason=UPTIME_BUDGET"
    return 0
  fi
  log "FILE begin=$1 uptime=$UPTIME"
  if [ -n "$marked_sample" ]; then serial_mark "$marked_sample" "$marked_pid" "$marked_start" "$1"; fi
  case "${1##*/}" in
    stack | syscall)
      if bounded_read 1 "$1" >&3 2>&3; then
        rc=0
      else
        rc=$?
        read_error "$1" "returncode=$rc read_timeout_seconds=1"
      fi
      ;;
    *)
      # 普通小字段使用 Bash 内建读取，避免每个字段启动 timeout/cat。
      if mapfile -t lines 2>&3 <"$1"; then
        rc=0
        [ "${#lines[@]}" = 0 ] || printf '%s\n' "${lines[@]}" >&3
      else
        rc=$?
        read_error "$1" "returncode=$rc builtin_read=1"
      fi
      ;;
  esac
  end_uptime=UNAVAILABLE
  if ! IFS=' ' read -r end_uptime _ignored <"$PROC_ROOT/uptime"; then read_error uptime_file_end; fi
  log "FILE end=$1 returncode=$rc uptime=$end_uptime"
  if [ -n "$marked_sample" ]; then
    if ! { printf '%s event=read-end sample=%s uptime=%s pid=%s start_ticks=%s file=%s returncode=%s\n' "$MARK" "$marked_sample" "$end_uptime" "$marked_pid" "$marked_start" "$1" "$rc" >>"$SERIAL"; } 2>/dev/null; then
      read_error serial read_end_marker_failed
    fi
  fi
}

capture_mappings() {
  local source output rc mapping_uptime _ignored
  mapping_uptime=UNAVAILABLE
  if ! IFS=' ' read -r mapping_uptime _ignored <"$PROC_ROOT/uptime"; then read_error mapping_uptime; fi
  log "MAPPING_WINDOW begin uptime=$mapping_uptime after_samples=$SAMPLES timing=LATER_THAN_SNAPSHOTS"
  for source in kallsyms modules; do
    if [ "$source" = kallsyms ]; then output=$KALLSYMS_LOG; else output=$MODULES_LOG; fi
    if {
      printf '%s mapping=%s diagnostic_only=1\n' "$MARK" "$source" >"$output" &&
        bounded_read 2 "$PROC_ROOT/$source" >>"$output"
    } 2>&3; then
      log "MAPPING source=$source output=$output status=CAPTURED"
    else
      rc=$?
      read_error "$PROC_ROOT/$source" "mapping_capture_failed returncode=$rc read_timeout_seconds=2"
    fi
  done
  if awk 'NF>=3 && $1 ~ /^[[:xdigit:]]+$/ && $1 !~ /^0+$/ {seen=1; exit} END {exit !seen}' "$KALLSYMS_LOG"; then
    log 'KALLSYMS addresses=VISIBLE'
  else
    log 'KALLSYMS addresses=RESTRICTED_OR_UNAVAILABLE kptr_restrict_unchanged=1'
  fi
  mapping_uptime=UNAVAILABLE
  if ! IFS=' ' read -r mapping_uptime _ignored <"$PROC_ROOT/uptime"; then read_error mapping_uptime_end; fi
  log "MAPPING_WINDOW end uptime=$mapping_uptime"
}

snapshot() {
  local index pid start kind directory task utc key values end_uptime _end_seconds marked=0
  local required_age=${SAMPLE_AGES[$SAMPLES]:-} age
  read_uptime || return 0
  if ! budget_reason; then return 0; fi
  SAMPLES=$((SAMPLES + 1))
  observer_stat snapshot-begin "$UPTIME"
  if ! utc=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>&3); then utc=UNAVAILABLE; read_error date; fi
  log "SNAPSHOT begin sample=$SAMPLES uptime=$UPTIME utc=$utc targets=${#TARGET_PIDS[@]}"
  dump_file "$PROC_ROOT/uptime"
  log 'GLOBAL_STAT begin'
  if [ -r "$PROC_ROOT/stat" ]; then
    while IFS=' ' read -r key values; do
      case "$key" in
        cpu | cpu[0-9]* | ctxt | btime | processes | procs_running | procs_blocked) printf '%s %s\n' "$key" "$values" >&3 ;;
        intr | softirq) printf '%s total=%s\n' "$key" "${values%% *}" >&3 ;;
      esac
    done <"$PROC_ROOT/stat"
  else
    read_error "$PROC_ROOT/stat"
  fi
  log 'GLOBAL_STAT end'
  for key in loadavg pressure/cpu pressure/io pressure/memory; do dump_file "$PROC_ROOT/$key"; done
  for index in "${!TARGET_PIDS[@]}"; do
    pid=${TARGET_PIDS[$index]}; start=${TARGET_STARTS[$index]}; kind=${TARGET_KINDS[$index]}
    directory="$PROC_ROOT/$pid"
    if ! read_uptime || [ "$UPTIME_SECONDS" -ge "$UPTIME_LIMIT" ]; then
      log "PROCESS skipped pid=$pid reason=UPTIME_BUDGET"
      break
    fi
    age=$((UPTIME_CENTISECONDS - FIRST_SEEN_CENTISECONDS[$pid]))
    if [ -z "$required_age" ] || [ "$age" -lt "$((required_age * 100))" ]; then
      log "PROCESS skipped pid=$pid start_ticks=$start kind=$kind reason=BELOW_SAMPLE_AGE observed_age_centiseconds=$age"
      continue
    fi
    read_stat_identity "$directory" || continue
    if [ "$PROC_START" != "$start" ]; then
      log "SKIP pid=$pid expected_start_ticks=$start observed_start_ticks=$PROC_START reason=PID_REUSED_BEFORE_SNAPSHOT"
      continue
    fi
    log "PROCESS begin pid=$pid start_ticks=$start kind=$kind uptime=$UPTIME"
    for key in comm cgroup stat status wchan; do dump_file "$directory/$key"; done
    # 首个目标的主线程栈与 host 采样共用同一次读取的 begin/end 标记。
    if ! read_stat_identity "$directory" || [ "$PROC_START" != "$start" ]; then
      log "PROCESS end pid=$pid start_ticks=$start uptime=$UPTIME evidence_identity=EXITED_OR_CHANGED_BEFORE_STACK"
      continue
    fi
    if [ "$marked" = 0 ]; then
      dump_file "$directory/task/$pid/stack" "$SAMPLES" "$pid" "$start"
      marked=1
    else
      dump_file "$directory/task/$pid/stack"
    fi
    for key in stack syscall; do dump_file "$directory/$key"; done
    for task in "$directory"/task/[0-9]*; do
      [ -d "$task" ] || continue
      [ "${task##*/}" != "$pid" ] || continue
      dump_file "$task/stack"
      [ "$UPTIME_SECONDS" -lt "$UPTIME_LIMIT" ] || break
    done
    if read_stat_identity "$directory"; then
      if [ "$PROC_START" != "$start" ]; then
        log "PROCESS identity_changed pid=$pid expected_start_ticks=$start observed_start_ticks=$PROC_START evidence_identity=AMBIGUOUS"
      fi
    fi
    if ! read_uptime; then UPTIME=UNAVAILABLE; fi
    log "PROCESS end pid=$pid start_ticks=$start uptime=$UPTIME"
  done
  end_uptime=UNAVAILABLE
  if IFS=' ' read -r end_uptime _end_seconds <"$PROC_ROOT/uptime"; then :; else read_error uptime_end; fi
  log "SNAPSHOT end sample=$SAMPLES uptime=$end_uptime"
  observer_stat snapshot-end "$end_uptime"
}

normal_main() {
  local boot_id=UNKNOWN unexpected_rc=0 original_rc=0 sample_ages
  if ! exec 3>>"$LOG"; then
    log 'END status=LOG_OPEN_FAILED'
    return 0
  fi
  LOG_OPEN=1
  trap 'unexpected_rc=$?; READ_ERRORS=$((READ_ERRORS + 1)); log "ERROR unexpected_exit_status=$unexpected_rc line=$LINENO"' ERR
  trap 'original_rc=$?; if [ "$FINISHED" != 1 ]; then log "END status=UNEXPECTED_EXIT original_rc=$original_rc samples=$SAMPLES read_errors=$READ_ERRORS"; fi; trap - EXIT; exit 0' EXIT
  if [ "$EUID" != 0 ]; then log 'END status=ROOT_REQUIRED'; FINISHED=1; return 0; fi
  if [ -e "$ONCE" ] || [ -L "$ONCE" ]; then
    log 'END status=FIRST_BOOT_ALREADY_RECORDED'
    FINISHED=1
    return 0
  fi
  # 第一个串口与自身 stat 记录之前不启动 id/getconf 等子进程。
  if ! read_uptime; then log 'END status=UPTIME_UNAVAILABLE'; FINISHED=1; return 0; fi
  observer_stat observer-begin "$UPTIME"
  if ! { printf '%s event=observer-start uptime=%s\n' "$MARK" "$UPTIME" >"$SERIAL"; } 2>/dev/null; then
    read_error serial observer_start_marker_failed
  fi
  if ! IFS= read -r boot_id <"$PROC_ROOT/sys/kernel/random/boot_id"; then read_error boot_id; fi
  set -o noclobber
  if ! printf '%s\n' "$boot_id" 2>/dev/null >"$ONCE"; then
    set +o noclobber
    read_error "$ONCE" create_failed
    log 'END status=FIRST_BOOT_MARKER_CREATE_FAILED'
    FINISHED=1
    return 0
  fi
  set +o noclobber
  printf -v sample_ages '%s,' "${SAMPLE_AGES[@]}"
  sample_ages=${sample_ages%,}
  log "HEADER format=2 diagnostic_only=1 boot_id=$boot_id interval_seconds=$PERIOD threshold_seconds=${SAMPLE_AGES[0]} uptime_limit=$UPTIME_LIMIT sample_limit=$SAMPLE_LIMIT sample_ages=$sample_ages"
  log 'CLOCK process_identity=pid_and_raw_starttime age_basis=FIRST_OBSERVATION_ELAPSED process_real_age=UNKNOWN clk_tck=NOT_QUERIED'
  while :; do
    if ! read_uptime; then STOP_REASON=UPTIME_UNAVAILABLE; break; fi
    if ! budget_reason; then break; fi
    scan_targets
    if [ "$TRIGGERED" = 0 ] && has_long_running_target; then
      TRIGGERED=1
      log "TRIGGER uptime=$UPTIME threshold_seconds=${SAMPLE_AGES[0]} age_basis=FIRST_OBSERVATION_ELAPSED targets=${#TARGET_PIDS[@]}"
    fi
    if [ "${#TARGET_PIDS[@]}" -gt 0 ] && has_long_running_target; then snapshot; fi
    if ! read_uptime; then STOP_REASON=UPTIME_UNAVAILABLE; break; fi
    if ! budget_reason; then break; fi
    if ! sleep "$PERIOD"; then read_error sleep; STOP_REASON=SLEEP_INTERRUPTED; break; fi
  done
  # /proc/modules 可能等待模块锁；映射采集晚于全部采样窗口并有独立读预算。
  if [ "$TRIGGERED" = 1 ]; then capture_mappings; fi
  if ! read_uptime; then UPTIME=UNAVAILABLE; fi
  observer_stat observer-end "$UPTIME"
  log "END status=$STOP_REASON triggered=$TRIGGERED samples=$SAMPLES read_errors=$READ_ERRORS"
  FINISHED=1
  return 0
}

self_test() {
  local temp temp_parent resolved original_root=$PROC_ROOT result key i before_errors
  temp_parent=$(realpath -- "${TMPDIR:-/tmp}") || return 1
  [ -d "$temp_parent" ] || return 1
  temp=$(mktemp -d "$temp_parent/dvt-coldboot-stacks-fixture.XXXXXX") || return 1
  PROC_ROOT="$temp/proc"; LOG="$temp/stacks.log"; SERIAL="$temp/serial.log"
  KALLSYMS_LOG="$temp/kallsyms.log"; MODULES_LOG="$temp/modules.log"
  mkdir -p "$PROC_ROOT/42/task/42" "$PROC_ROOT/43" "$PROC_ROOT/44" "$PROC_ROOT/$$" "$PROC_ROOT/pressure" || return 1
  exec 3>>"$LOG"; LOG_OPEN=1
  fixture_stat() {
    printf '%s (%s) S' "$1" "$2"
    for ((i=4; i<=21; i++)); do printf ' 0'; done
    printf ' %s 0\n' "$3"
  }
  fixture_stat 42 modprobe 1000 >"$PROC_ROOT/42/stat"; printf 'modprobe\n' >"$PROC_ROOT/42/comm"
  fixture_stat "$$" bash 0 >"$PROC_ROOT/$$/stat"
  printf '19.99 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets
  if has_long_running_target; then result=1; else result=0; fi
  [ "$result" = 0 ] || return 1
  printf '24.98 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets
  if has_long_running_target; then return 1; fi
  printf '24.99 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets; has_long_running_target || return 1
  fixture_stat 42 modprobe 1950 >"$PROC_ROOT/42/stat"; scan_targets
  if has_long_running_target; then return 1; fi
  printf '29.98 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets
  if has_long_running_target; then return 1; fi
  printf '29.99 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets; has_long_running_target || return 1
  # 第一份参考采完后，剩余预算只允许持续至少 30 秒的目标触发。
  SAMPLES=1
  if has_long_running_target; then return 1; fi
  printf '54.99 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets; has_long_running_target || return 1
  SAMPLES=5
  if has_long_running_target; then return 1; fi
  printf '94.99 0\n' >"$PROC_ROOT/uptime"; read_uptime; scan_targets; has_long_running_target || return 1
  SAMPLES=0
  grep -q 'PID_REUSE pid=42' "$LOG" || return 1
  printf 'udevadm\n' >"$PROC_ROOT/43/comm"; fixture_stat 43 udevadm 100 >"$PROC_ROOT/43/stat"
  printf '%s\0' /usr/bin/udevadm settle private_not_collected >"$PROC_ROOT/43/cmdline"
  scan_targets; [ "${#TARGET_PIDS[@]}" = 1 ] || return 1
  printf '%s\0' /usr/bin/udevadm trigger private_not_collected >"$PROC_ROOT/43/cmdline"
  scan_targets; [ "${#TARGET_PIDS[@]}" = 2 ] || return 1
  printf 'systemd-sysuser\n' >"$PROC_ROOT/44/comm"; fixture_stat 44 systemd-sysuser 200 >"$PROC_ROOT/44/stat"
  scan_targets; [ "${#TARGET_PIDS[@]}" = 3 ] || return 1
  [ "${TARGET_KINDS[2]}" = sysusers ] || return 1
  UPTIME_SECONDS=239; SAMPLES=5; budget_reason || return 1
  SAMPLES=6; if budget_reason; then return 1; fi; [ "$STOP_REASON" = SAMPLE_BUDGET ] || return 1
  SAMPLES=0; UPTIME_SECONDS=240; if budget_reason; then return 1; fi; [ "$STOP_REASON" = UPTIME_LIMIT ] || return 1
  UPTIME_SECONDS=1; budget_reason || return 1
  # 目标暂时全部消失仍继续监测；不消耗 snapshot 或宿主 GDB 预算。
  TARGET_PIDS=(); TARGET_STARTS=(); TARGET_KINDS=(); budget_reason || return 1
  fixture_stat 42 modprobe 1000 >"$PROC_ROOT/42/stat"
  printf 'cpu 1 2 3\nctxt 4\n' >"$PROC_ROOT/stat"
  for key in loadavg pressure/cpu pressure/io pressure/memory; do printf 'fixture\n' >"$PROC_ROOT/$key"; done
  for key in cgroup status wchan stack syscall; do printf 'fixture\n' >"$PROC_ROOT/42/$key"; done
  printf 'thread_fixture\n' >"$PROC_ROOT/42/task/42/stack"
  scan_targets; printf '100.00 0\n' >"$PROC_ROOT/uptime"
  SAMPLES=0; before_errors=$READ_ERRORS; snapshot
  [ "$SAMPLES" = 1 ] && [ "$READ_ERRORS" -gt "$before_errors" ] || return 1
  grep -q 'sample=1 .*event=read-begin .*task/42/stack' "$SERIAL" || return 1
  grep -q 'event=read-end sample=1 .*task/42/stack returncode=0' "$SERIAL" || return 1
  grep -q 'SNAPSHOT end sample=1' "$LOG" && grep -q 'thread_fixture' "$LOG" || return 1
  grep -q 'OBSERVER_STAT phase=snapshot-begin' "$LOG" && grep -q 'OBSERVER_STAT phase=snapshot-end' "$LOG" || return 1
  if grep -q private_not_collected "$LOG"; then return 1; fi
  printf '0000000000000000 T fixture\n' >"$PROC_ROOT/kallsyms"; : >"$PROC_ROOT/modules"
  capture_mappings; grep -q 'KALLSYMS addresses=RESTRICTED_OR_UNAVAILABLE' "$LOG" || return 1
  # 模拟 timeout 的原始 124 状态；不等待、不向任何真实进程发信号。
  bounded_read() { return 124; }
  dump_file "$PROC_ROOT/42/stack"
  capture_mappings
  grep -q 'returncode=124 read_timeout_seconds=1' "$LOG" || return 1
  grep -q 'mapping_capture_failed returncode=124 read_timeout_seconds=2' "$LOG" || return 1
  exec 3>&-; LOG_OPEN=0; PROC_ROOT=$original_root
  resolved=$(realpath -e -- "$temp") || return 1
  [ "${resolved%/*}" = "$temp_parent" ] &&
    [[ "${resolved##*/}" =~ ^dvt-coldboot-stacks-fixture\.[A-Za-z0-9]{6}$ ]] || return 1
  rm -rf -- "$resolved"
  printf 'PASS fixture: first-observation threshold, PID reuse reset, udev trigger/sysusers selection, budgets, read failures/timeouts, thread stacks, restricted symbols and no cmdline logging\n'
}

case "${1:-}" in
  --self-test) self_test; exit "$?" ;;
  '') normal_main; exit 0 ;;
  *) printf '%s only --self-test is accepted\n' "$MARK" >&2; exit 2 ;;
esac
