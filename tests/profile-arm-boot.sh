#!/usr/bin/env bash
# 临时原生 ARM 启动诊断；采样失败单独留证，最终退出码仍来自原平台运行器。
set -uo pipefail
umask 077
export LC_ALL=C

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)" || exit 2
cd -- "$root" || exit 2
profile="$root/.tmp/arm-boot-profile"
[ ! -e "$profile" ] && [ ! -L "$profile" ] || { echo 'Profile directory already exists; preserve it.' >&2; exit 2; }
mkdir -p -- "$root/.tmp" && mkdir -- "$profile" || exit 2
errors="$profile/diagnostic-errors.log"
runner_pid=''; perf_launcher=''; perf_pid=''; perf_start=''; qemu_pid=''; qemu_start=''

identity() {
  local row; local -a fields=()
  IFS= read -r row 2>/dev/null <"/proc/$1/stat" || return 1
  IFS=' ' read -r -a fields <<<"${row##*) }"
  [ "${fields[0]:-Z}" != Z ] && [[ "${fields[19]:-}" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' "${fields[19]}"
}

snapshot() {
  local label="$1" path task cgroup
  {
    date -u +%FT%TZ
    for path in /proc/meminfo /proc/loadavg /proc/stat /proc/self/cgroup; do
      printf '\n--- %s ---\n' "$path"; cat -- "$path"
    done
    cgroup="$(awk -F: '$1=="0" {print $3}' /proc/self/cgroup)"
    for path in cpu.stat cpu.max cpu.pressure memory.current memory.max; do
      printf '\n--- cgroup %s ---\n' "$path"
      cat -- "/sys/fs/cgroup${cgroup}/$path"
    done
    if [ -n "$qemu_pid" ] && [ "$(identity "$qemu_pid")" = "$qemu_start" ]; then
      for task in "/proc/$qemu_pid"/task/*; do
        printf '\n--- %s ---\n' "$task"
        cat -- "$task/stat" "$task/schedstat" "$task/wchan"
      done
      if [ "$label" = sample-end ] && [ -f "/tmp/perf-$qemu_pid.map" ]; then
        cp -- "/tmp/perf-$qemu_pid.map" "$profile/perf-$qemu_pid.map"
      fi
    fi
  } >"$profile/host-$label.log" 2>&1
}

stop_perf() {
  local signal attempt
  [ -n "$perf_pid" ] && [ -n "$perf_start" ] || return 0
  for signal in INT TERM KILL; do
    [ "$(identity "$perf_pid")" = "$perf_start" ] || return 0
    # 只操作本次启动并核对 starttime 的 perf PID；绝不触碰 QEMU 或全局进程。
    # 日志归 runner 用户；这里刻意不让 sudo 接管重定向。
    # shellcheck disable=SC2024
    sudo -n kill -s "$signal" -- "$perf_pid" >>"$errors" 2>&1 || return 1
    for ((attempt=0; attempt<10; attempt++)); do
      [ "$(identity "$perf_pid")" = "$perf_start" ] || return 0
      sleep 1
    done
  done
}
trap 'stop_perf' EXIT

gdb_sample() {
  local reason="$1" deadline=$((SECONDS + 240)) next_sample remaining sample=0 result=0 status=COMPLETED
  local started ended output
  mkdir -- "$profile/gdb" || return 2
  printf 'method=gdb\nreason=%s\nrequested_seconds=240\ninterval_seconds=8\n' "$reason" >"$profile/gdb/method.txt"
  if ! gdb --version >"$profile/gdb/version.txt" 2>>"$errors"; then
    printf 'FAILED: gdb is unavailable\n' >"$profile/gdb/status.txt"; return 2
  fi
  cat >"$profile/gdb/commands.gdb" <<'GDB'
thread apply all bt 8
python
import gdb,json
for thread in gdb.selected_inferior().threads():
    item={'thread':thread.num,'ptid':list(thread.ptid)}
    try:
        thread.switch()
        gdb.newest_frame().select()
        item['host_pc']=int(gdb.parse_and_eval('$pc'))
    except Exception as error:
        item['host_pc_error']=str(error)
    try:
        cpu=int(gdb.parse_and_eval('current_cpu'))
        item['current_cpu']=cpu
        if cpu:
            item['env_pc']=int(gdb.parse_and_eval('((ARMCPU*)current_cpu)->env.pc'))
    except Exception as error:
        item['guest_pc_error']=str(error)
    print(json.dumps(item),flush=True)
end
detach
quit
GDB
  printf 'sample\tmonotonic_start_ns\tmonotonic_end_ns\texit_code\n' >"$profile/gdb/samples.tsv"
  while [ "$SECONDS" -lt "$deadline" ]; do
    if [ "$(identity "$qemu_pid")" != "$qemu_start" ] || ! kill -0 "$runner_pid" 2>/dev/null; then
      status=TARGET_EXITED_OR_CHANGED; result=2; break
    fi
    remaining=$((deadline - SECONDS))
    # 单次最多 10s + 5s 强制收敛，不在 240s 窗口末尾再开启一个长 attach。
    if [ "$remaining" -lt 15 ]; then sleep "$remaining"; break; fi
    next_sample=$((SECONDS + 8))
    output="$profile/gdb/sample-$sample.log"
    started="$(python3 -c 'import time; print(time.monotonic_ns())')"
    printf 'monotonic_start_ns=%s\npid=%s\nstarttime=%s\n' "$started" "$qemu_pid" "$qemu_start" >"$output"
    # 只读符号、寄存器 PC 和栈；禁止 inferior 函数调用，不打印参数缓存或内存字符串。
    # 日志刻意由 runner 用户创建。
    # shellcheck disable=SC2024
    sudo -n timeout --signal=TERM --kill-after=5s 10s gdb -nx -batch \
      -iex 'set debuginfod enabled off' -iex 'set pagination off' \
      -iex 'set print frame-arguments none' -iex 'set may-call-functions off' \
      -p "$qemu_pid" -x "$profile/gdb/commands.gdb" >>"$output" 2>&1
    result=$?
    ended="$(python3 -c 'import time; print(time.monotonic_ns())')"
    printf 'monotonic_end_ns=%s\nexit_code=%s\n' "$ended" "$result" >>"$output"
    printf '%s\t%s\t%s\t%s\n' "$sample" "$started" "$ended" "$result" >>"$profile/gdb/samples.tsv"
    sample=$((sample + 1))
    snapshot "gdb-$sample"
    # ptrace 拒绝、超时或其他非零结果都立即收敛，不循环相同的确定性失败。
    if [ "$result" -ne 0 ]; then status=FAILED; break; fi
    remaining=$((next_sample - SECONDS))
    if [ "$remaining" -gt 0 ]; then sleep "$remaining"; fi
  done
  printf 'status=%s\nsamples=%s\nexit_code=%s\n' "$status" "$sample" "$result" >"$profile/gdb/status.txt"
  return "$result"
}

snapshot before-runner
binary="$(readlink -f -- "$root/.tmp/qemu-arm-setm/bin/qemu-system-aarch64")"
if [ -x "$binary" ]; then
  sha256sum -- "$binary" >"$profile/qemu-binary.sha256"
  cp -- "$root/.tmp/qemu-arm-setm/evidence/build-receipt.json" "$profile/build-receipt.json" 2>>"$errors"
  mkdir -- "$profile/bin"
  # exec 保持平台运行器的直接 QEMU 子 PID；仅增加诊断输出，不改原启动参数。
  printf '#!/usr/bin/env bash\nexec %q -perfmap -qmp %q "$@"\n' \
    "$binary" "unix:$profile/qmp.sock,server=on,wait=off" >"$profile/bin/qemu-system-aarch64"
  chmod 0700 "$profile/bin/qemu-system-aarch64"
  export PATH="$profile/bin:$PATH"
else
  printf 'Built ELF is unavailable: %s\n' "$binary" >>"$errors"
fi

python3 tests/platform-vm.py --platform ubuntu2604 --arch arm64 --resource-profile adaptive \
  --ubuntu-release-upgrade-source 0.3.0-rc.2 >"$profile/runner.log" 2>&1 &
runner_pid=$!
printf '%s\n' "$runner_pid" >"$profile/runner.pid"
printf 'Platform runner PID: %s\n' "$runner_pid"

# 限定诊断自身的发现窗口；不更改、停止或缩短原运行器的任何期限。
discovery_deadline=$((SECONDS + 600))
while [ "$SECONDS" -lt "$discovery_deadline" ] && kill -0 "$runner_pid" 2>/dev/null; do
  children=''
  IFS= read -r children <"/proc/$runner_pid/task/$runner_pid/children" 2>/dev/null || :
  IFS=' ' read -r -a child_pids <<<"$children"
  for child in "${child_pids[@]}"; do
    [[ "$child" =~ ^[1-9][0-9]*$ ]] || continue
    executable="$(readlink -f -- "/proc/$child/exe" 2>/dev/null)"
    if [ "$executable" = "$binary" ] && qemu_start="$(identity "$child")"; then
      qemu_pid="$child"; break
    fi
  done
  [ -z "$qemu_pid" ] || break
  sleep 1
done

perf=''
for candidate in /usr/lib/linux-tools/*/perf; do
  [ -f "$candidate" ] && [ -x "$candidate" ] || continue
  if "$candidate" --version >"$profile/perf-version.log" 2>>"$errors"; then
    perf="$(readlink -f -- "$candidate")"; break
  fi
done
printf '%s\n' "$perf" >"$profile/perf-binary.txt"

if [ -n "$qemu_pid" ] && { [ "${ARM_BOOT_SAMPLER:-perf}" = gdb ] || [ -n "$perf" ]; }; then
  printf 'pid=%s\nstarttime=%s\nexe=%s\n' "$qemu_pid" "$qemu_start" "$binary" >"$profile/qemu-process.txt"
  sha256sum -- "/proc/$qemu_pid/exe" >"$profile/qemu-process.sha256" 2>>"$errors"
  tr '\0' '\n' <"/proc/$qemu_pid/cmdline" >"$profile/qemu-argv.txt"
  snapshot sample-start
  if [ "${ARM_BOOT_SAMPLER:-perf}" = gdb ]; then
    printf 'NOT_RUN: explicit GDB diagnostic; prior cpu-clock PMU sampling is unsupported.\n' >"$profile/perf-status.txt"
    gdb_sample 'explicit ARM_BOOT_SAMPLER=gdb; confirmed cpu-clock PMU sampling failure'
    printf '%s\n' "$?" >"$profile/gdb-exit-code"
  else
  : >"$profile/perf.pid"
  # 日志由当前用户创建，只有 perf 本体提权。
  # shellcheck disable=SC2024
  sudo -n bash -c 'printf "%s\n" "$$" >"$1"; shift; exec "$@"' bash "$profile/perf.pid" \
    "$perf" record -e cpu-clock -F 49 --call-graph dwarf -p "$qemu_pid" -o "$profile/perf.data" \
    >"$profile/perf-record.log" 2>&1 &
  perf_launcher=$!
  # sudo 的直接子壳 exec 为实际 perf；先核对 ELF，才登记可发送信号的身份。
  for ((attempt=0; attempt<10; attempt++)); do
    candidate_pid="$(cat "$profile/perf.pid")"
    if [[ "$candidate_pid" =~ ^[1-9][0-9]*$ ]] &&
      [ "$(sudo -n readlink -f -- "/proc/$candidate_pid/exe" 2>>"$errors")" = "$perf" ]; then
      perf_pid="$candidate_pid"; perf_start="$(identity "$perf_pid")"; break
    fi
    kill -0 "$perf_launcher" 2>/dev/null || break
    sleep 1
  done
  sample_started=$SECONDS
  sample_deadline=$((SECONDS + 240)); next_snapshot=$((SECONDS + 30))
  while [ -n "$perf_start" ] && [ "$SECONDS" -lt "$sample_deadline" ] &&
    [ "$(identity "$perf_pid")" = "$perf_start" ] &&
    [ "$(identity "$qemu_pid")" = "$qemu_start" ] && kill -0 "$runner_pid" 2>/dev/null; do
    if [ "$SECONDS" -ge "$next_snapshot" ]; then
      snapshot "sample-$SECONDS"; next_snapshot=$((SECONDS + 30))
    fi
    sleep 2
  done
  stop_perf
  if [ -z "$perf_start" ] && kill -0 "$perf_launcher" 2>/dev/null; then
    printf 'No verified perf PID; terminate only this invocation of sudo.\n' >>"$errors"
    kill -TERM "$perf_launcher" 2>>"$errors" || :
  fi
  wait "$perf_launcher"; perf_rc=$?
  printf '%s\n' "$perf_rc" >"$profile/perf-exit-code"
  printf 'requested_seconds=240\nelapsed_seconds=%s\nfrequency_hz=49\nevent=cpu-clock\ncallgraph=dwarf\n' \
    "$((SECONDS - sample_started))" >"$profile/sampling-window.txt"
  if [ "$perf_rc" -ne 0 ] && grep -Eq "Hardware (doesn't|does not) support sampling|overflow-interrupts" "$profile/perf-record.log"; then
    gdb_sample 'perf cpu-clock explicitly reports unsupported sampling/overflow-interrupts'
    printf '%s\n' "$?" >"$profile/gdb-exit-code"
  fi
  fi
  snapshot sample-end
  python3 - "$profile/qmp.sock" >"$profile/qmp-info-jit.jsonl" 2>"$profile/qmp-error.log" <<'PY'
import json,socket,sys
with socket.socket(socket.AF_UNIX) as sock:
    sock.settimeout(5); sock.connect(sys.argv[1]); stream=sock.makefile('rwb')
    print(json.dumps(json.loads(stream.readline())),flush=True)
    for number,command in enumerate(({'execute':'qmp_capabilities'},
            {'execute':'human-monitor-command','arguments':{'command-line':'info jit'}}),1):
        command['id']=number; stream.write(json.dumps(command).encode()+b'\n'); stream.flush()
        while True:
            reply=json.loads(stream.readline()); print(json.dumps(reply),flush=True)
            if reply.get('id')==number and ('return' in reply or 'error' in reply): break
PY
  printf '%s\n' "$?" >"$profile/qmp-exit-code"
  if [ -f "$profile/perf.data" ]; then
    sudo -n chown -- "$(id -u):$(id -g)" "$profile/perf.data" 2>>"$errors"
    "$perf" report --stdio --no-children --percent-limit 1 --sort dso,symbol \
      --input "$profile/perf.data" >"$profile/perf-report.txt" 2>"$profile/perf-report-error.log"
    printf '%s\n' "$?" >"$profile/perf-report-exit-code"
  fi
else
  printf 'Sampling unavailable: qemu_pid=%s perf=%s\n' "$qemu_pid" "$perf" >>"$errors"
fi

# 只解除本次 listener 的路径，保留运行中的 QEMU；artifact 不包含 Unix socket。
if [ -S "$profile/qmp.sock" ]; then rm -- "$profile/qmp.sock"; fi
printf 'Sampling phase finished; original platform runner remains authoritative.\n' >"$profile/SAMPLING_FINISHED.tmp"
mv -- "$profile/SAMPLING_FINISHED.tmp" "$profile/SAMPLING_FINISHED"
wait "$runner_pid"; runner_rc=$?
snapshot runner-exit
# 若 QEMU 晚于诊断发现窗口才启动，仍在最终 artifact 前解除本次 socket 路径。
if [ -S "$profile/qmp.sock" ]; then rm -- "$profile/qmp.sock"; fi
printf '%s\n' "$runner_rc" >"$profile/runner-exit-code.tmp"
mv -- "$profile/runner-exit-code.tmp" "$profile/runner-exit-code"
printf 'Original platform runner exited: %s\n' "$runner_rc"
exit "$runner_rc"
