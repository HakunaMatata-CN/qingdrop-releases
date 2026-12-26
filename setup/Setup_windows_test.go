//go:build windows && amd64

// SPDX-License-Identifier: GPL-2.0-only
//
package main

import (
	"fmt"
	"os"
	"os/exec"
	"strings"
	"syscall"
	"testing"
	"unsafe"
)

func TestRegistry(t *testing.T) {
	base := fmt.Sprintf(`Software\QingDropSetupTest-%d\`, os.Getpid())
	key := `HKCU\` + base
	reg := func(args ...string) {
		if b, e := exec.Command("reg.exe", args...).CombinedOutput(); e != nil {
			t.Fatal(e, string(b))
		}
	}
	if i, e := detect(syscall.HKEY_CURRENT_USER, base); e != nil || i.present || i.addon || i.service {
		t.Fatal(i, e)
	}
	reg("add", key+hostID, "/f", "/reg:64")
	defer reg("delete", strings.TrimSuffix(key, `\`), "/f", "/reg:64")
	if _, e := detect(syscall.HKEY_CURRENT_USER, base); e == nil {
		t.Fatal("empty existing key mistaken for clean install")
	}
	for field, value := range map[string]string{"DisplayName": "nekodrop 版本 1.2.3", "Publisher": "nekodrop project", "DisplayVersion": "1.2.3"} {
		reg("add", key+hostID, "/v", field, "/t", "REG_SZ", "/d", value, "/f", "/reg:64")
	}
	i, e := detect(syscall.HKEY_CURRENT_USER, base)
	if ch, _ := pick(i, "1.2.3"); e != nil || ch != compare {
		t.Fatal(i, e)
	}
	reg("add", key+ownerKey, "/f", "/reg:64")
	i, e = detect(syscall.HKEY_CURRENT_USER, base)
	if ch, _ := pick(i, "1.2.3"); e != nil || ch != alreadyInstalled {
		t.Fatal(i, e)
	}
}

func TestProcess(t *testing.T) {
	if os.Getenv("QD_MOCK_PROCESS") == "yes" {
		os.Exit(37)
	}
}

func TestWindowsLaunch(t *testing.T) {
	var info shellInfo
	if unsafe.Sizeof(info) != 112 || unsafe.Offsetof(info.process) != 104 {
		t.Fatal("SHELLEXECUTEINFOW layout")
	}
	p, e := os.Executable()
	if e != nil {
		t.Fatal(e)
	}
	b, e := os.ReadFile(p)
	if e != nil {
		t.Fatal(e)
	}
	data := string(b)
	t.Setenv("QD_MOCK_PROCESS", "yes")
	code, e := install(data, sum(data), []string{"-test.run=^TestProcess$"}, readOnly, startWizard)
	if code != 37 || e != nil {
		t.Fatal("expected child return 37", code, e)
	}
}
