// License: GPLv3 Copyright: 2026, Kovid Goyal, <kovid at kovidgoyal.net>

package utils

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestConfigDirUsesBrandName(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(home, ".config"))
	t.Setenv("XDG_CONFIG_DIRS", "")
	t.Setenv("KITTY_CONFIG_DIRECTORY", "")
	expected := filepath.Join(home, ".config", "stand")
	if got := ConfigDirForName("kitty.conf"); got != expected {
		t.Fatalf("ConfigDirForName() = %#v, expected %#v", got, expected)
	}
	if _, err := os.Stat(expected); err == nil {
		t.Fatalf("ConfigDirForName() created %s", expected)
	}
	custom := filepath.Join(home, "custom")
	t.Setenv("KITTY_CONFIG_DIRECTORY", custom)
	if got := ConfigDirForName("kitty.conf"); got != custom {
		t.Fatalf("ConfigDirForName() with KITTY_CONFIG_DIRECTORY = %#v, expected %#v", got, custom)
	}
}

func TestCacheDirUsesBrandName(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)
	t.Setenv("XDG_CACHE_HOME", filepath.Join(home, "cache"))
	t.Setenv("KITTY_CACHE_DIRECTORY", "")
	if got := cache_dir_path(); !strings.HasSuffix(got, string(os.PathSeparator)+"stand") {
		t.Fatalf("cache_dir_path() = %#v, expected it to end in /stand", got)
	}
}
