// SPDX-License-Identifier: GPL-2.0-only
package main

import (
	"crypto/sha256"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"testing"
)

func TestRoutes(t *testing.T) {
	host := func(v string) installed {
		return installed{present: true, name: "nekodrop 版本 " + v, vendor: "nekodrop project", version: v}
	}
	product := func(v string) installed {
		return installed{present: true, name: "轻传 QingDrop 版本 " + v, vendor: "QingDrop (unofficial NekoDrop UI)", version: v}
	}
	withAddon := host("1.3.10")
	withAddon.addon = true
	foreign := host("1.3.10")
	foreign.vendor = "Unknown"
	invalid := host("1.3.10")
	invalid.name = "NekoDrop runtime"
	invalid.name += " QingDrop"
	english := host("1.3.10")
	english.name = "NekoDrop version 1.3.10"
	rows := []struct {
		name  string
		state installed
		want  choice
	}{
		{"fresh", installed{}, full}, {"matching", host("1.3.10"), compare}, {"english", english, compare}, {"wrong", host("1.3.1"), stop},
		{"newer host", host("1.4.0"), stop}, {"preview", host("1.3.10-preview"), stop}, {"foreign", foreign, stop}, {"mixed", invalid, stop},
		{"existing addon", withAddon, alreadyInstalled}, {"upgrade", product("1.3.9"), full}, {"repair", product("1.3.10"), full},
		{"downgrade", product("1.3.11"), stop}, {"orphan service", installed{service: true}, stop}, {"orphan addon", installed{addon: true}, stop},
		{"unknown", installed{present: true}, stop}, {"corrupt version", product("1"), stop},
	}
	for _, row := range rows {
		t.Run(row.name, func(t *testing.T) {
			ch, msg := pick(row.state, "1.3.10")
			if ch != row.want || (msg != "") != (ch == stop || ch == alreadyInstalled) {
				t.Errorf("got %v, %s", ch, msg)
			}
		})
	}
}

func TestInstallerFlags(t *testing.T) {
	args, silent, err := parameters(nil)
	if err != nil || silent || !slices.Equal(args, []string{"/LANG=zh"}) {
		t.Fatal(args, silent, err)
	}
	flags := []string{"/SILENT", "/NORESTART", "/SHOWAPP", "/LANG=en"}
	a, s, err := parameters(flags)
	if err != nil || !s || !slices.Equal(a, flags) {
		t.Fatal(a, s, err)
	}
	if _, _, e := parameters([]string{"/DIR=C:\\Other"}); e == nil {
		t.Fatal("unsafe directory override")
	}
}

func sum(data string) string { return fmt.Sprintf("%x", sha256.Sum256([]byte(data))) }

func TestCheckedLaunch(t *testing.T) {
	const file = "Inert fixture"
	called := 0
	var directory string
	start := func(p string, args []string) (int, error) {
		called++
		directory = filepath.Dir(p)
		b, e := os.ReadFile(p)
		if e != nil || string(b) != file || !slices.Equal(args, []string{"/LANG=zh"}) {
			t.Fatal(p, e, args)
		}
		return 2, nil
	}
	if _, err := install(file, sum("wrong"), nil, os.Open, start); err == nil || called != 0 {
		t.Fatal("corrupted installer opened")
	}
	code, err := install(file, sum(file), []string{"/LANG=zh"}, os.Open, start)
	if err != nil || called != 1 || code != 2 {
		t.Fatal(called, err, code)
	}
	if _, e := os.Stat(directory); !os.IsNotExist(e) {
		t.Fatal("temporary directory remains", directory)
	}
	p := filepath.Join(t.TempDir(), "既有文件.txt")
	if saveNew(p, file) != nil || saveNew(p, "replaced") == nil {
		t.Fatal("existing file overwritten")
	}
}
