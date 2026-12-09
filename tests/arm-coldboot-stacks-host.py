#!/usr/bin/env python3
"""临时冷启动诊断：串口标记触发有界、只读的宿主 GDB 采样。"""
import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time


_MARKER = re.compile(
    rb'\[DVT-COLDBOOT-STACK\] sample=([1-6]) uptime=([0-9]{1,12}(?:\.[0-9]{1,9})?)(?=\s|$)'
)
_OBSERVE_SECONDS = 600
_READ_END = re.compile(rb'\[DVT-COLDBOOT-STACK\] event=read-end sample=([1-6]) uptime=([0-9.]+) pid=(\d+) start_ticks=(\d+) file=(\S+) returncode=(\d+)')
_ATTACH_LIMIT = 3
# 实测独立触发会先耗尽全局预算；为实际 guest 栈窗口保留两次。
_INDEPENDENT_ATTACH_LIMIT = 1
_GDB_COMMANDS = '''python
import gdb,json,time,os
failed=False
sample_started=time.monotonic_ns()
soft_deadline=time.monotonic()+5

def emit(value):
    print(json.dumps(value),flush=True)

def stopped_stamp(event):
    try:
        serial_size=os.stat(dvt_serial_path).st_size
    except Exception:
        serial_size=None
    return {'event':event,'host_monotonic_ns':time.monotonic_ns(),
            'serial_size_bytes':serial_size}

def optional(expression):
    try:
        return int(gdb.parse_and_eval(expression))
    except Exception as error:
        return {'unavailable':str(error)}

def page_work(frame):
    result={'frame':frame.name(),'locals':{},'page_pointers':{}}
    frame.select()
    for name in ('ram_addr','mem_vaddr','start','last','size','len','paddr0','paddr1',
                 'pindex0','pindex1','n','n1','running_cpus'):
        result['locals'][name]=optional(name)
    for name in ('pd','p'):
        address=optional('(uintptr_t)'+name)
        result['page_pointers'][name]=address
        if not isinstance(address,int) or address==0:
            continue
        item={'address':address,'count_limit':256}
        try:
            page=gdb.parse_and_eval(name)
            link=int(page.dereference()['first_tb'])
            seen=set()
            while link and len(seen)<256 and time.monotonic()<soft_deadline:
                if link in seen:
                    item['cycle_detected']=True
                    break
                seen.add(link)
                tb=gdb.Value(link & ~1).cast(gdb.lookup_type('TranslationBlock').pointer())
                link=int(tb.dereference()['page_next'][link & 1])
            item['tb_count_lower_bound']=len(seen)
            item['complete']=link==0
            if link and 'cycle_detected' not in item:
                item['truncated']='COUNT_OR_TIME_LIMIT'
        except Exception as error:
            item['unavailable']=str(error)
        result[name]=item
    if frame.name()=='process_queued_cpu_work':
        result['work_item']={name:optional('wi->'+name) for name in ('exclusive','done','free','data.host_int')}
        function=optional('(uintptr_t)wi->func')
        result['work_item']['function_address']=function
        if isinstance(function,int):
            try:
                result['work_item']['function_symbol']=gdb.execute('info symbol '+hex(function),to_string=True).strip()
            except Exception as error:
                result['work_item']['function_symbol']={'unavailable':str(error)}
    tb=optional('(uintptr_t)tb')
    if isinstance(tb,int) and tb:
        result['tb']={'address':tb,'pc':optional('tb->pc'),
                      'page_addr0':optional('tb->page_addr[0]'),
                      'page_addr1':optional('tb->page_addr[1]')}
    return result

emit(stopped_stamp('inferior_stopped'))
try:
    emit({'event':'shared_state','pending_cpus':optional('pending_cpus'),
          'tb_flush_count':optional('tb_ctx.tb_flush_count'),
          'tb_phys_invalidate_count':optional('tb_ctx.tb_phys_invalidate_count')})
    for thread in gdb.selected_inferior().threads():
        item={'thread':thread.num,'ptid':list(thread.ptid)}
        try:
            thread.switch()
            newest=gdb.newest_frame()
            newest.select()
            item['host_pc']=int(gdb.parse_and_eval('$pc'))
            cpu=int(gdb.parse_and_eval('current_cpu'))
            item['current_cpu']=cpu
            if cpu:
                item['env_pc']=int(gdb.parse_and_eval('((ARMCPU*)current_cpu)->env.pc'))
                item['cpu_index']=int(gdb.parse_and_eval('current_cpu->cpu_index'))
                item['cpu_state']={name:optional('current_cpu->'+name) for name in
                                   ('running','has_waiter','exclusive_context_count','exit_request')}
            limit=64 if cpu else 8
            item['backtrace']=gdb.execute('bt '+str(limit),to_string=True)
            frame=newest
            frames=[]
            work=[]
            while frame is not None and len(frames)<limit and time.monotonic()<soft_deadline:
                name=frame.name() or '<unknown>'
                frames.append(name)
                if cpu and len(work)<8 and (name.startswith(('tb_','do_tb_','page_collection_')) or
                                           name in ('notdirty_write','start_exclusive','exclusive_idle','process_queued_cpu_work')):
                    work.append(page_work(frame))
                frame=frame.older()
            item['frames']=frames
            item['caller_chain_complete']=frame is None
            if frame is not None:
                item['caller_chain_truncated']='DEPTH_OR_TIME_LIMIT'
            item['work']=work
            newest.select()
        except Exception as error:
            item['read_error']=str(error)
            failed=True
        emit(item)
        if time.monotonic()>=soft_deadline:
            emit({'event':'sample_truncated','reason':'SOFT_TIME_LIMIT'})
            break
finally:
    emit(stopped_stamp('before_detach'))
    gdb.execute('detach')
gdb.execute('quit 2' if failed else 'quit 0')
end
'''


class SerialUnitWatch:
    """guest 观察器自身迟滞时，按串口未完成单元触发独立宿主样本。"""
    def __init__(self):
        self.boots = 0
        self.root = False
        self.active = {}
        self.last_sample = None
        self.samples = 0

    def feed(self, line, now):
        # 仅解析固定单元名，不保存 OSC 中的主机标识或其他串口内容。
        clean = re.sub(rb'\x1b\[[0-?]*[ -/]*[@-~]', b'', line)
        if b'Linux version ' in clean:
            self.boots += 1
            self.root = False
            self.active.clear()
        if self.boots != 1:
            return
        if b'Stopped ' in clean and b'initrd-switch-root.service' in clean:
            self.root = True
        if not self.root:
            return
        for unit in (b'modprobe@efi_pstore', b'systemd-udev-trigger',
                     b'systemd-tmpfiles-setup-de', b'systemd-sysusers'):
            if unit not in clean:
                continue
            if b'Starting ' in clean:
                self.active.setdefault(unit.decode(), now)
            elif any(word in clean for word in (b'Finished ', b'Failed ', b'Stopped ')):
                self.active.pop(unit.decode(), None)

    def due(self, now, wait_hint=None):
        if self.samples >= _INDEPENDENT_ATTACH_LIMIT or (self.last_sample is not None and now - self.last_sample < 2):
            return None
        # 上轮约 16–24 秒的成功路径已经有样本；保留独立触发给长迟滞。
        eligible = [(start, unit) for unit, start in self.active.items() if now - start >= 45]
        if not eligible and not (wait_hint and self.active):
            return None
        start, unit = min(eligible or [(start, unit) for unit, start in self.active.items()])
        self.samples += 1
        self.last_sample = now
        result={'sample': 'host-' + str(self.samples), 'guest_uptime': None,
                'source': 'vcpu-futex-with-running-peer' if wait_hint else 'serial-unit-age', 'unit': unit,
                'unit_unfinished_host_seconds': now - start}
        if wait_hint:
            result['vcpu_wait_observations']=wait_hint
        return result


class VcpuWaitWatch:
    """按 MTTCG 的确切线程名读取等待线索，触发后由 GDB 核实关系。"""
    def __init__(self, pid, proc_root=Path('/proc')):
        self.tasks = proc_root / str(pid) / 'task'
        self.last_poll = None
        self.history = []
        self.read_errors = 0
        self.matched_polls = 0
        self.longest_window_seconds = 0.0

    def sample(self, now, enabled):
        if not enabled:
            self.history = []
            return None
        if self.last_poll is not None and now - self.last_poll < 0.2:
            return None
        self.last_poll = now
        cpus = []
        try:
            for task in self.tasks.iterdir():
                name = (task / 'comm').read_text().strip()
                if not re.fullmatch(r'CPU [01]/TCG', name):
                    continue
                raw = (task / 'stat').read_text()
                fields = raw[raw.rfind(')') + 2:].split()
                runtime = int((task / 'schedstat').read_text().split()[0])
                cpus.append({'tid': int(task.name), 'name': name, 'state': fields[0],
                             'start_ticks': int(fields[19]), 'runtime_ns': runtime,
                             'wchan': (task / 'wchan').read_text().strip()})
        except (OSError, ValueError, IndexError):
            self.read_errors += 1
            self.history = []
            return None
        cpus.sort(key=lambda value: value['name'])
        if len(cpus) != 2 or {cpu['name'] for cpu in cpus} != {'CPU 0/TCG', 'CPU 1/TCG'}:
            self.history = []
            return None
        self.matched_polls += 1
        waiting = [cpu for cpu in cpus if cpu['state'] == 'S' and 'futex' in cpu['wchan']]
        if len(waiting) != 1:
            self.history = []
            return None
        waiter = waiting[0]
        peer = next(cpu for cpu in cpus if cpu['tid'] != waiter['tid'])
        observation = {'host_monotonic_seconds': now, 'waiter': waiter, 'peer': peer}
        if self.history:
            previous = self.history[-1]
            same_pair = all(observation[role]['tid'] == previous[role]['tid'] and
                            observation[role]['start_ticks'] == previous[role]['start_ticks']
                            for role in ('waiter', 'peer'))
            if (not same_pair or peer['runtime_ns'] <= previous['peer']['runtime_ns'] or
                    now - previous['host_monotonic_seconds'] > 0.6):
                self.history = []
        self.history.append(observation)
        # 一秒持续观察至少有头尾两点；队列仅保留最近约两秒。
        self.history = self.history[-12:]
        duration = now - self.history[0]['host_monotonic_seconds']
        self.longest_window_seconds = max(self.longest_window_seconds, duration)
        if duration < 1:
            return None
        return list(self.history)


def _stamp():
    return {'host_monotonic_ns': time.monotonic_ns(),
            'host_utc': datetime.datetime.now(datetime.timezone.utc).isoformat()}


def _write_json(path, value):
    temporary = path.with_suffix(path.suffix + '.tmp')
    temporary.write_text(json.dumps(value, indent=2) + '\n', encoding='utf-8')
    temporary.replace(path)


def _read(path):
    try:
        limit = 262144
        with path.open('rb') as stream:
            data = stream.read(limit + 1)
        captured = data[:limit].decode('utf-8', errors='replace')
        if len(data) > limit:
            return {'truncated': True, 'captured': captured,
                    'captured_bytes': limit, 'limit_bytes': limit}
        return captured
    except OSError as error:
        return {'error': type(error).__name__, 'message': str(error)}


def _identity(pid):
    # comm 可含空格或括号；最后一个 ')' 后的第 20 个字段是 starttime。
    stat = (Path('/proc') / str(pid) / 'stat').read_text()
    return int(stat[stat.rfind(')') + 2:].split()[19])


def _snapshot(pid):
    proc = Path('/proc')
    target = proc / str(pid)
    result = {'started': _stamp(), 'host': {}, 'qemu': {}, 'threads': {}, 'cgroup': {}}
    for name in ['stat', 'meminfo', 'loadavg', 'pressure/cpu', 'pressure/memory', 'pressure/io']:
        result['host'][name] = _read(proc / name)
    for name in ['stat', 'status', 'io', 'cgroup']:
        result['qemu'][name] = _read(target / name)
    try:
        threads = sorted((target / 'task').iterdir(), key=lambda path: int(path.name))
        for thread in threads:
            result['threads'][thread.name] = {
                name: _read(thread / name) for name in ['stat', 'schedstat', 'wchan']}
    except OSError as error:
        result['threads_error'] = {'type': type(error).__name__, 'message': str(error)}
    raw = result['qemu']['cgroup']
    if isinstance(raw, str):
        unified = next((line[3:] for line in raw.splitlines() if line.startswith('0::')), None)
        if unified is not None and '..' not in Path(unified).parts:
            # 使用 QEMU 自身的 cgroup，不能假定 observer 与目标在同一组。
            group = Path('/sys/fs/cgroup') / unified.lstrip('/')
            result['cgroup']['path'] = str(group)
            for name in ['cpu.stat', 'cpu.max', 'cpu.pressure', 'memory.current',
                         'memory.max', 'memory.events', 'memory.pressure', 'io.pressure']:
                result['cgroup'][name] = _read(group / name)
        else:
            result['cgroup']['unavailable'] = 'no supported unified cgroup path'
    result['finished'] = _stamp()
    return result


def _same_vm(vm, starttime):
    if vm.poll() is not None:
        return False
    try:
        return _identity(vm.pid) == starttime
    except (OSError, ValueError, IndexError):
        return False


def _attach(pid, commands, logfile):
    argv = ['sudo', '-n', 'timeout', '--signal=TERM', '--kill-after=2s', '8s',
            'gdb', '-nx', '-batch', '-iex', 'set debuginfod enabled off',
            '-iex', 'set pagination off', '-iex', 'set print frame-arguments none',
            '-iex', 'set print entry-values no', '-iex', 'set may-call-functions off',
            '-p', str(pid), '-x', str(commands)]
    with logfile.open('wb') as output:
        try:
            # GNU timeout 管理其 GDB 子进程；不向 QEMU 发送任何信号。
            return subprocess.run(argv, stdout=output, stderr=subprocess.STDOUT,
                                  timeout=12).returncode
        except subprocess.TimeoutExpired:
            output.write(b'\nObserver outer timeout; GDB sample incomplete.\n')
            return 124


def observe(vm, serial_path: Path, evidence: Path, stop):
    """观察最多 600 host 秒；诊断异常只落盘，不传播到原运行器。"""
    directory = Path(evidence) / 'stacks-host'
    summary = {'diagnostic_only': True, 'acceptance_evidence': False,
               'pid': vm.pid, 'started': _stamp(), 'observe_seconds': _OBSERVE_SECONDS,
               'attach_limit': _ATTACH_LIMIT, 'attach_attempts': 0,
               'independent_attach_limit': _INDEPENDENT_ATTACH_LIMIT,
               'attach_total_seconds': 0.0, 'markers': [],
               'interpretation': [
                   'GDB attach pauses QEMU threads and can change guest timing.',
                   'env.pc is saved QEMU state and may lag the executing guest instruction.',
                   'current_cpu can remain set while the vCPU thread waits; inspect its host stack.',
                   'Backtrace samples are observations, not CPU usage percentages.',
                   'Guest /proc/PID/stack does not provide a userspace stack; empty output is inconclusive.',
                   'Guest task state R alone does not distinguish userspace from kernel execution.',
                   'No QEMU resume signal is sent if debugger cleanup fails; inspect post-sample thread states.',
                   'Host cgroup counters can include other processes in the same cgroup.',
                   'serial-unit-age uses host receipt time, not guest process age; console buffering can delay or suppress it.',
                   'Independent host samples are not proof that guest kernel stacks were captured concurrently.']}
    try:
        directory.mkdir(parents=True, exist_ok=True)
        commands = directory / 'commands.gdb'
        commands.write_text('python dvt_serial_path = ' + repr(str(Path(serial_path).resolve()))
                            + '\n' + _GDB_COMMANDS, encoding='utf-8')
        started = time.monotonic()
        starttime = _identity(vm.pid)
        summary['starttime'] = starttime
        _write_json(directory / 'host-start.json', _snapshot(vm.pid))
        offset = 0
        pending = b''
        samples = set()
        unit_watch = SerialUnitWatch()
        vcpu_watch = VcpuWaitWatch(vm.pid)
        reason = 'OBSERVATION_LIMIT'
        while time.monotonic() - started < _OBSERVE_SECONDS:
            if stop.is_set():
                reason = 'STOPPED'
                break
            if not _same_vm(vm, starttime):
                reason = 'TARGET_EXITED_OR_CHANGED'
                break
            try:
                with Path(serial_path).open('rb') as stream:
                    if os.fstat(stream.fileno()).st_size < offset:
                        offset = 0
                        pending = b''
                    stream.seek(offset)
                    chunk = stream.read(65536)
                    offset = stream.tell()
                    received = _stamp()
            except FileNotFoundError:
                chunk = b''
                received = _stamp()
            pending += chunk.replace(b'\r', b'\n')
            lines = pending.split(b'\n')
            pending = lines.pop()
            # 只保留有限尾部，不保存或解释其他串口文本。
            pending = pending[-8192:]
            candidates = []
            for line in lines:
                unit_watch.feed(line, time.monotonic())
                for end in _READ_END.finditer(line):
                    summary.setdefault('guest_read_ends', []).append({
                        'sample': int(end[1]), 'guest_uptime': end[2].decode(),
                        'pid': int(end[3]), 'start_ticks': int(end[4]),
                        'file': end[5].decode('ascii', errors='replace'), 'returncode': int(end[6]),
                        'received': dict(received)})
                for match in _MARKER.finditer(line):
                    candidates.append({'sample': int(match[1]), 'guest_uptime': match[2].decode('ascii'),
                                       'source': 'guest-stack-marker', 'received': dict(received)})
            wait_hint = vcpu_watch.sample(time.monotonic(), bool(unit_watch.active) and
                                          unit_watch.samples < _INDEPENDENT_ATTACH_LIMIT)
            independent = unit_watch.due(time.monotonic(), wait_hint)
            if independent is not None:
                independent['received'] = _stamp()
                candidates.append(independent)
            for marker in candidates:
                summary['markers'].append(marker)
                index = len(summary['markers'])
                if marker['sample'] in samples:
                    marker['skipped'] = 'DUPLICATE_SAMPLE'
                elif summary['attach_attempts'] >= _ATTACH_LIMIT:
                    marker['skipped'] = 'ATTACH_LIMIT'
                elif stop.is_set() or time.monotonic() - started > _OBSERVE_SECONDS - 12:
                    marker['skipped'] = 'STOPPED_OR_INSUFFICIENT_TIME'
                elif not _same_vm(vm, starttime):
                    marker['skipped'] = 'TARGET_EXITED_OR_CHANGED'
                else:
                    samples.add(marker['sample'])
                    prefix = f'marker-{index:03d}-sample-{marker["sample"]}'
                    _write_json(directory / (prefix + '-before.json'), _snapshot(vm.pid))
                    if (not _same_vm(vm, starttime) or stop.is_set() or
                            time.monotonic() - started > _OBSERVE_SECONDS - 12):
                        marker['skipped'] = 'TARGET_CHANGED_STOPPED_OR_INSUFFICIENT_TIME'
                    else:
                        summary['attach_attempts'] += 1
                        marker['attach_started'] = _stamp()
                        marker['receive_to_attach_seconds'] = (
                            marker['attach_started']['host_monotonic_ns'] -
                            marker['received']['host_monotonic_ns']) / 1e9
                        try:
                            marker['returncode'] = _attach(vm.pid, commands,
                                                           directory / (prefix + '.log'))
                        except Exception as error:
                            marker['returncode'] = -1
                            marker['error'] = {'type': type(error).__name__, 'message': str(error)}
                        finally:
                            marker['attach_finished'] = _stamp()
                            marker['attach_seconds'] = (
                                marker['attach_finished']['host_monotonic_ns'] -
                                marker['attach_started']['host_monotonic_ns']) / 1e9
                            summary['attach_total_seconds'] += marker['attach_seconds']
                        marker['same_target_after_attach'] = _same_vm(vm, starttime)
                        after = (_snapshot(vm.pid) if marker['same_target_after_attach']
                                 else {'target_exited_or_changed': True, 'observed': _stamp()})
                        _write_json(directory / (prefix + '-after.json'), after)
                _write_json(directory / f'marker-{index:03d}.json', marker)
                if marker.get('returncode', 0) != 0:
                    reason = 'ATTACH_FAILED'
                    break
            if reason == 'ATTACH_FAILED':
                break
            stop.wait(0.05)
        summary['vcpu_wait_watch'] = {'read_errors': vcpu_watch.read_errors,
                                      'matched_two_named_vcpu_polls': vcpu_watch.matched_polls,
                                      'longest_matching_window_seconds': vcpu_watch.longest_window_seconds,
                                      'poll_interval_seconds': 0.2, 'maximum_continuity_gap_seconds': 0.6}
        summary['status'] = reason
    except Exception as error:
        summary['status'] = 'OBSERVER_ERROR'
        summary['error'] = {'type': type(error).__name__, 'message': str(error)}
    finally:
        summary['finished'] = _stamp()
        try:
            _write_json(directory / 'observer-status.json', summary)
        except Exception as error:
            # 不回显采集内容；证据目录不可写仍不能改变原运行器结果。
            print('Coldboot observer status write failed: ' + type(error).__name__,
                  file=sys.stderr, flush=True)
