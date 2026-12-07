#!/usr/bin/env python
# License: GPL v3 Copyright: 2026, Kovid Goyal <kovid at kovidgoyal.net>

import fcntl
import json
import os
import socket
import subprocess
import sys
from contextlib import ExitStack, closing, suppress

from kitty.constants import kitty_exe

from .base import BaseTest


class TestSingleInstance(BaseTest):
    def test_single_instance_client(self):
        # Test that a client can talk to a single instance socket belonging to
        # the same user. Linux uses the abstract socket namespace, macOS a
        # socket file in the per-user cache dir guarded by a lock file. The
        # socket is named after stand, so stand never talks to a running kitty.
        group = f'test-{os.getpid()}'
        name = f'stand-ipc-{os.geteuid()}-{group}'
        with closing(socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)) as server, ExitStack() as stack:
            if sys.platform.startswith('linux'):
                server.bind('\0' + name)
            elif sys.platform == 'darwin':
                path = os.path.join(subprocess.check_output(['getconf', 'DARWIN_USER_CACHE_DIR']).decode().strip(), name)
                lock = os.open(f'{path}.lock', os.O_CREAT | os.O_WRONLY, 0o600)
                stack.callback(os.close, lock)
                stack.callback(os.unlink, f'{path}.lock')
                fcntl.lockf(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                with suppress(FileNotFoundError):
                    os.unlink(path)
                server.bind(path)
                stack.callback(os.unlink, path)
            else:
                self.skipTest('Only Linux and macOS are tested')
            server.listen()
            env = os.environ.copy()
            env['KITTY_SINGLE_INSTANCE_TEST'] = 'xyz'
            p = subprocess.Popen(
                [kitty_exe(), '--single-instance', f'--instance-group={group}', '--title', 'si-test-title'],
                env=env,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
            try:
                with closing(server.accept()[0]) as peer:
                    data = b''
                    while True:
                        d = peer.recv(8192)
                        if not d:
                            break
                        data += d
                output = p.communicate(timeout=30)[0].decode()
            finally:
                if p.poll() is None:
                    p.kill()
                    p.wait()
            self.assertEqual(p.returncode, 0, f'kitty --single-instance failed with output: {output}')
            msg = json.loads(data.decode('utf-8'))
            self.assertEqual(msg['cmd'], 'new_instance')
            self.assertIn('si-test-title', msg['args'])
            self.assertEqual(msg['cwd'], os.getcwd())
            self.assertEqual(msg['environ'].get('KITTY_SINGLE_INSTANCE_TEST'), 'xyz')
