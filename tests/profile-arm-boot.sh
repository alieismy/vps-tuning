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
      if [ -f "/tmp/perf-$qemu_pid.map" ]; then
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

if [ -n "$qemu_pid" ] && [ -n "$perf" ]; then
  printf 'pid=%s\nstarttime=%s\nexe=%s\n' "$qemu_pid" "$qemu_start" "$binary" >"$profile/qemu-process.txt"
  sha256sum -- "/proc/$qemu_pid/exe" >"$profile/qemu-process.sha256" 2>>"$errors"
  tr '\0' '\n' <"/proc/$qemu_pid/cmdline" >"$profile/qemu-argv.txt"
  snapshot sample-start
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
