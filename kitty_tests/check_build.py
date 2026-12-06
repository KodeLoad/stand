#!/usr/bin/env python
# License: GPLv3 Copyright: 2021, Kovid Goyal <kovid at kovidgoyal.net>


import json
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest
from functools import partial

from .base import BaseTest


class TestBuild(BaseTest):
    def test_exe(self) -> None:
        from kitty.constants import kitten_exe, kitty_exe, slangc, str_version

        exe = kitty_exe()
        self.assertTrue(os.access(exe, os.X_OK))
        self.assertTrue(os.path.isfile(exe))
        self.assertIn('kitty', os.path.basename(exe))
        exe = kitten_exe()
        self.assertTrue(os.access(exe, os.X_OK))
        self.assertTrue(os.path.isfile(exe))
        self.assertIn(str_version, subprocess.check_output([exe, '--version']).decode())
        self.assertTrue(shutil.which(slangc()[0]), f'slang compiler: {slangc()[0]} not found on PATH: {os.environ["PATH"]}')

    def test_loading_extensions(self) -> None:
        import kitty.fast_data_types as fdt
        from kittens.transfer import rsync

        del fdt, rsync

    def test_slang_build(self) -> None:
        from kitty.shaders.slang import test_slang_build

        test_slang_build()

    def test_macos_dictation_forwarding(self) -> None:
        from kitty.constants import glfw_path, is_macos

        if not is_macos or not shutil.which('clang'):
            self.skipTest('Dictation smoke test is macOS only and requires clang')
        cocoa_module = glfw_path('cocoa')
        probe = textwrap.dedent("""\
            #import <AppKit/AppKit.h>
            #import <dlfcn.h>
            #import <objc/runtime.h>
            #import <objc/message.h>

            static int start_calls = 0;
            static int stop_calls = 0;
            static id last_sender = nil;

            static void fake_start_dictation(id self, SEL _cmd, id sender) {
                (void)self; (void)_cmd;
                start_calls++;
                last_sender = sender;
            }

            static void fake_stop_dictation(id self, SEL _cmd, id sender) {
                (void)self; (void)_cmd;
                stop_calls++;
                last_sender = sender;
            }

            static void require_true(BOOL condition, const char *message) {
                if (!condition) {
                    fprintf(stderr, "FAIL: %s\\n", message);
                    exit(1);
                }
            }

            int main(void) {
                @autoreleasepool {
                    [NSApplication sharedApplication];
                    void *handle = dlopen(@@COCOA_MODULE@@, RTLD_NOW | RTLD_GLOBAL);
                    require_true(handle != NULL, dlerror());

                    SEL start = NSSelectorFromString(@"startDictation:");
                    SEL stop = NSSelectorFromString(@"stopDictation:");
                    Method start_method = class_getInstanceMethod([NSApplication class], start);
                    Method stop_method = class_getInstanceMethod([NSApplication class], stop);
                    require_true(start_method != NULL, "NSApplication startDictation: missing");
                    require_true(stop_method != NULL, "NSApplication stopDictation: missing");
                    method_setImplementation(start_method, (IMP)fake_start_dictation);
                    method_setImplementation(stop_method, (IMP)fake_stop_dictation);

                    Class view_cls = NSClassFromString(@"GLFWContentView");
                    Class context_cls = NSClassFromString(@"GLFWTextInputContext");
                    require_true(view_cls != Nil, "GLFWContentView class not loaded");
                    require_true(context_cls != Nil, "GLFWTextInputContext class not loaded");

                    SEL init_with_glfw_window = NSSelectorFromString(@"initWithGlfwWindow:");
                    id view = ((id (*)(id, SEL, void *)) objc_msgSend)([view_cls alloc], init_with_glfw_window, NULL);
                    require_true(view != nil, "GLFWContentView initWithGlfwWindow: failed");
                    require_true([view respondsToSelector:start], "GLFWContentView does not expose startDictation:");
                    require_true([view respondsToSelector:stop], "GLFWContentView does not expose stopDictation:");

            #pragma clang diagnostic push
            #pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    [view performSelector:start withObject:@"menu sender"];
            #pragma clang diagnostic pop
                    require_true(start_calls == 1, "startDictation: action was not forwarded to NSApplication");
                    require_true([(id)last_sender isEqual:@"menu sender"], "startDictation: forwarded wrong sender");

                    [view doCommandBySelector:start];
                    require_true(start_calls == 2, "doCommandBySelector:startDictation: was swallowed");
                    require_true(last_sender == view, "doCommandBySelector:startDictation: should forward self as sender");

                    id context = [view inputContext];
                    require_true(context != nil, "GLFWContentView inputContext missing");
                    require_true([context isKindOfClass:context_cls], "GLFWContentView inputContext has wrong class");
                    [context doCommandBySelector:stop];
                    require_true(stop_calls == 1, "GLFWTextInputContext did not forward stopDictation:");
                    require_true(last_sender == nil, "GLFWTextInputContext should forward nil sender");

                    printf("dictation forwarding probe passed\\n");
                }
                return 0;
            }
        """).replace('@@COCOA_MODULE@@', json.dumps(cocoa_module))
        with tempfile.TemporaryDirectory() as tdir:
            src = os.path.join(tdir, 'dictation_probe.m')
            exe = os.path.join(tdir, 'dictation_probe')
            with open(src, 'w') as f:
                f.write(probe)
            nm = subprocess.run(['nm', '-g', cocoa_module], capture_output=True, text=True)
            asan_flags = ['-fsanitize=address,undefined', '-fno-omit-frame-pointer'] if '__asan_init' in nm.stdout else []
            cp = subprocess.run(['clang', '-framework', 'AppKit'] + asan_flags + [src, '-o', exe], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            self.assertEqual(cp.returncode, 0, cp.stdout)
            cp = subprocess.run([exe], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            self.assertEqual(cp.returncode, 0, cp.stdout)
            self.assertIn('dictation forwarding probe passed', cp.stdout)

    def test_glfw_modules(self) -> None:
        from kitty.constants import glfw_path, is_macos

        linux_backends = ['x11']
        if not self.is_ci:
            linux_backends.append('wayland')
        modules = ['cocoa'] if is_macos else linux_backends
        for name in modules:
            path = glfw_path(name)
            self.assertTrue(os.path.isfile(path), f'{path} is not a file')
            self.assertTrue(os.access(path, os.X_OK), f'{path} is not executable')

    def test_all_kitten_names(self) -> None:
        from kittens.runner import all_kitten_names

        names = all_kitten_names()
        self.assertIn('diff', names)
        self.assertIn('hints', names)
        self.assertGreater(len(names), 8)

    def test_filesystem_locations(self) -> None:
        from kitty.constants import fonts_dir, local_docs, logo_png_file, shell_integration_dir, terminfo_dir

        zsh = os.path.join(shell_integration_dir, 'zsh')
        self.assertTrue(os.path.isdir(terminfo_dir), f'Terminfo dir: {terminfo_dir}')
        self.assertTrue(os.path.exists(logo_png_file), f'Logo file: {logo_png_file}')
        self.assertTrue(os.path.exists(zsh), f'Shell integration: {zsh}')
        nsfm = os.path.join(fonts_dir, 'SymbolsNerdFontMono-Regular.ttf')
        self.assertTrue(os.path.exists(nsfm), f'Logo file: {nsfm}')

        def is_executable(x):
            mode = os.stat(x).st_mode
            q = stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH
            return mode & q == q

        for x in ('kitty', 'kitten'):
            x = os.path.join(shell_integration_dir, 'ssh', x)
            self.assertTrue(is_executable(x), f'{x} is not executable')
        if getattr(sys, 'frozen', False):
            self.assertTrue(os.path.isdir(local_docs()), f'Local docs: {local_docs()}')

    def test_cache_dir_brand(self) -> None:
        from kitty.constants import cache_dir

        if 'KITTY_CACHE_DIRECTORY' not in os.environ:
            self.assertEqual(os.path.basename(cache_dir()), 'stand')

    def test_version_brand(self) -> None:
        import re

        from kitty.cli import version
        from kitty.constants import kitty_exe, str_version
        from kitty.fast_data_types import KITTY_VERSION_SUFFIX

        cp = subprocess.run([kitty_exe(), '--version'], capture_output=True)
        self.assertEqual(cp.stdout.decode(), f'stand {str_version}{KITTY_VERSION_SUFFIX} (based on kitty)\n')
        plain = re.sub(r'\x1b\[[0-9;]*m', '', version())
        self.assertTrue(plain.startswith(f'stand {str_version}'), plain)
        self.assertTrue(plain.endswith('(based on kitty)'), plain)

    def test_default_wm_class(self) -> None:
        from kitty.simple_cli_definitions import kitty_options_spec

        spec = kitty_options_spec()
        cls_spec = spec[spec.index('dest=cls') :].split('\n', 2)[1]
        self.assertEqual(cls_spec, 'default=stand')

    def test_macos_plist_identity(self) -> None:
        import plistlib

        from kitty.constants import is_macos, kitty_exe

        if not is_macos:
            self.skipTest('macOS only')
        exe_dir = os.path.dirname(os.path.realpath(kitty_exe()))
        if exe_dir.endswith('/Contents/MacOS'):
            plist = os.path.join(exe_dir, '..', 'Info.plist')
        else:
            plist = os.path.join(exe_dir, 'kitty.app', 'Contents', 'Info.plist')
        with open(plist, 'rb') as f:
            pl = plistlib.load(f)
        self.assertEqual(pl['CFBundleName'], 'stand')
        self.assertEqual(pl['CFBundleDisplayName'], 'stand')
        self.assertEqual(pl['CFBundleIdentifier'], 'net.kodeload.stand')
        self.assertEqual(pl['CFBundleIconFile'], 'stand.icns')
        self.assertNotIn('CFBundleIconName', pl)
        resources = os.path.join(os.path.dirname(plist), 'Resources')
        self.assertTrue(os.path.exists(os.path.join(resources, 'stand.icns')))
        self.assertFalse(os.path.exists(os.path.join(resources, 'Assets.car')))

    def test_stand_command(self) -> None:
        from kitty.constants import kitty_exe, str_version

        stand = os.path.join(os.path.dirname(kitty_exe()), 'stand')
        self.assertTrue(os.path.islink(stand), f'{stand} is not a symlink')
        self.assertTrue(os.path.samefile(stand, kitty_exe()))
        cp = subprocess.run([stand, '--version'], capture_output=True)
        self.assertTrue(cp.stdout.decode().startswith(f'stand {str_version}'), cp.stdout.decode())

    def test_stand_icons_shipped(self) -> None:
        import struct

        from kitty.constants import stand_icon_names, stand_icons_dir

        self.assertEqual(len(stand_icon_names), 12)
        for name in stand_icon_names:
            path = os.path.join(stand_icons_dir, f'{name}.png')
            with open(path, 'rb') as f:
                header = f.read(24)
            self.assertEqual(header[:8], b'\x89PNG\r\n\x1a\n', path)
            width, height = struct.unpack('>II', header[16:24])
            self.assertEqual(width, height, path)
            self.assertGreaterEqual(width, 100, path)
            # X11 refuses window icons larger than 128x128 (larger icons
            # would need a <name>-128.png next to them)
            self.assertLessEqual(width, 128, path)

    def test_resolve_app_icon(self) -> None:
        import tempfile

        from kitty.constants import config_dir, stand_icon_names, stand_icons_dir
        from kitty.utils import resolve_app_icon

        for name in stand_icon_names:
            self.assertEqual(resolve_app_icon(name), os.path.join(stand_icons_dir, f'{name}.png'))
        self.assertIsNone(resolve_app_icon('no-such-icon'))
        self.assertIsNone(resolve_app_icon('/no/such/file.png'))
        with tempfile.NamedTemporaryFile(suffix='.png') as f:
            self.assertEqual(resolve_app_icon(f.name), f.name)
        home = os.path.expanduser('~')
        with tempfile.NamedTemporaryFile(suffix='.png', dir=home) as f:
            self.assertEqual(resolve_app_icon('~/' + os.path.basename(f.name)), f.name)
        os.makedirs(config_dir, exist_ok=True)
        with tempfile.NamedTemporaryFile(suffix='.png', dir=config_dir) as f:
            self.assertEqual(resolve_app_icon(os.path.basename(f.name)), f.name)

    def test_custom_window_icon_with_config_none(self) -> None:
        import tempfile
        from unittest.mock import patch

        from kitty.constants import set_ignore_config_dir_files, stand_icons_dir
        from kitty.utils import get_custom_window_icon

        class Opts:
            app_icon = 'star'

        with tempfile.TemporaryDirectory() as tdir:
            with open(os.path.join(tdir, 'kitty.app.png'), 'wb') as f:
                f.write(b'x')
            for ignored, expected in ((False, os.path.join(tdir, 'kitty.app.png')), (True, os.path.join(stand_icons_dir, 'star.png'))):
                # --config=NONE skips the icon files in the config dir, but not app_icon
                get_custom_window_icon.clear_cached()
                set_ignore_config_dir_files(ignored)
                try:
                    with patch('kitty.utils.config_dir', tdir), patch('kitty.utils.get_options', return_value=Opts), patch('kitty.utils.is_macos', False):
                        self.assertEqual(get_custom_window_icon()[1], expected)
                finally:
                    set_ignore_config_dir_files(False)
                    get_custom_window_icon.clear_cached()

    def test_app_icon_needs_update(self) -> None:
        import tempfile

        from kitty.utils import app_icon_needs_update, record_app_icon

        with tempfile.TemporaryDirectory() as bundle:
            # the default icon is already the bundle's own icon: leave the bundle alone
            self.assertFalse(app_icon_needs_update(bundle, '/icons/minimal.png', 100, is_default=True))
            self.assertTrue(app_icon_needs_update(bundle, '/icons/star.png', 100, is_default=False))
            record_app_icon(bundle, '/icons/star.png', 100)
            self.assertFalse(app_icon_needs_update(bundle, '/icons/star.png', 100, is_default=False))
            # switching to an icon file older than the applied one still updates
            self.assertTrue(app_icon_needs_update(bundle, '/icons/arrow.png', 50, is_default=False))
            # editing the same icon file updates
            self.assertTrue(app_icon_needs_update(bundle, '/icons/star.png', 200, is_default=False))
            # going back to the default after customizing updates
            self.assertTrue(app_icon_needs_update(bundle, '/icons/minimal.png', 100, is_default=True))

    def test_macos_app_bundle(self) -> None:
        from kitty.utils import macos_app_bundle

        self.assertEqual(macos_app_bundle('/Applications/stand.app/Contents/MacOS'), '/Applications/stand.app')
        self.assertEqual(macos_app_bundle('/x/kitty/launcher/kitty.app/Contents/MacOS'), '/x/kitty/launcher/kitty.app')
        # a source build runs from kitty/launcher, which is not inside a bundle
        self.assertIsNone(macos_app_bundle('/x/stand/kitty/launcher'))
        self.assertIsNone(macos_app_bundle(''))

    def test_logout_keychain_service_is_stand(self) -> None:
        # kitty prunes keys under its service that it has no snapshot for, so
        # sharing kitty's service would let each app delete the other's keys
        from kitty.logout_session import KEYCHAIN_SERVICE

        self.assertEqual(KEYCHAIN_SERVICE, 'net.kodeload.stand.session-saved-at-logout')

    def test_ca_certificates(self):
        import ssl

        if not getattr(sys, 'frozen', False):
            self.skipTest('CA certificates are only tested on frozen builds')
        c = ssl.create_default_context()
        self.assertGreater(c.cert_store_stats()['x509_ca'], 2)

    def test_docs_url(self):
        from kitty.constants import website_url
        from kitty.utils import docs_url

        def run_tests(p, base, suffix='.html'):
            def t(x, e):
                self.ae(p(x), base + e)

            t('', 'index.html' if suffix == '.html' else '')
            t('conf', f'conf{suffix}')
            t('kittens/ssh#frag', f'kittens/ssh{suffix}#frag')
            t('#ref=confloc', f'conf{suffix}#confloc')
            t('#ref=conf-kitty-fonts', f'conf{suffix}#conf-kitty-fonts')
            t('#ref=conf-kitten-ssh-xxx', f'kittens/ssh{suffix}#conf-kitten-ssh-xxx')
            t('#ref=at_close_tab', f'remote-control{suffix}#at-close-tab')
            t('#ref=at-close-tab', f'remote-control{suffix}#at-close-tab')
            t('#ref=action-copy', f'actions{suffix}#copy')
            t('#ref=doc-/marks', f'marks{suffix}')

        run_tests(partial(docs_url, local_docs_root='/docs'), 'file:///docs/')
        w = website_url()
        run_tests(partial(docs_url, local_docs_root=None), w, '/')
        self.ae(docs_url('#ref=issues-123'), 'https://github.com/kovidgoyal/kitty/issues/123')

    def test_launcher_ensures_stdio(self):
        import subprocess

        from kitty.constants import kitty_exe

        exe = kitty_exe()
        cp = subprocess.run(
            [
                exe,
                '+runpy',
                f"""\
import os, sys
if sys.stdin:
    os.close(sys.stdin.fileno())
if sys.stdout:
    os.close(sys.stdout.fileno())
if sys.stderr:
    os.close(sys.stderr.fileno())
os.execlp({exe!r}, 'kitty', '+runpy', 'import sys; raise SystemExit(1 if sys.stdout is None or sys.stdin is None or sys.stderr is None else 0)')
""",
            ]
        )
        self.assertEqual(cp.returncode, 0)


def main() -> None:
    tests = unittest.defaultTestLoader.loadTestsFromTestCase(TestBuild)
    r = unittest.TextTestRunner(verbosity=4)
    result = r.run(tests)
    if result.errors or result.failures:
        raise SystemExit(1)
