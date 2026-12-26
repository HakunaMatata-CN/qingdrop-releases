// SPDX-License-Identifier: GPL-2.0-only
//go:build windows && amd64

package main

import (
	_ "embed"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"unsafe"
)

//go:embed payload/Build.exe
var fullSetup string

//go:embed payload/Compare.exe
var compareSetup string

//go:embed payload/source.zip
var sourceCode string

// These values are supplied by the packaging script. They are not user inputs.
var version, fullSHA, compareSHA string

const uninstall = `SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\`
const hostID = uninstall + `{6C1F2E7A-4B8E-4E57-9C61-5E2B1D0A9F31}_is1`
const addonID = uninstall + `{F9841848-C30C-4CA6-B166-BC063178D913}_is1`
const ownerKey = `SOFTWARE\QingDropCompare`
const serviceKey = `SYSTEM\CurrentControlSet\Services\NekoDropService`

func wide(s string) *uint16 { p, _ := syscall.UTF16PtrFromString(s); return p }

func readKey(root syscall.Handle, path string, fields ...*string) (bool, error) {
	var k syscall.Handle
	err := syscall.RegOpenKeyEx(root, wide(path), 0, syscall.KEY_QUERY_VALUE|syscall.KEY_WOW64_64KEY, &k)
	if err == syscall.ERROR_FILE_NOT_FOUND || err == syscall.ERROR_PATH_NOT_FOUND {
		return false, nil
	}
	if err != nil {
		return false, err
	}
	defer syscall.RegCloseKey(k)
	names := []string{"DisplayName", "Publisher", "DisplayVersion"}
	for i, p := range fields {
		var data [512]uint16
		var typ uint32
		count := uint32(unsafe.Sizeof(data))
		err = syscall.RegQueryValueEx(k, wide(names[i]), nil, &typ, (*byte)(unsafe.Pointer(&data[0])), &count)
		if err != nil {
			return false, err
		}
		if typ != syscall.REG_SZ || count < 2 || count%2 != 0 || count > uint32(unsafe.Sizeof(data)) || data[count/2-1] != 0 {
			return false, syscall.EINVAL
		}
		*p = syscall.UTF16ToString(data[:count/2])
	}
	return true, nil
}

func detect(root syscall.Handle, prefix string) (installed, error) {
	var info installed
	got, e := readKey(root, prefix+hostID, &info.name, &info.vendor, &info.version)
	if e != nil {
		return info, e
	}
	info.present = got
	for _, key := range []string{addonID, ownerKey} {
		exists, e := readKey(root, prefix+key)
		if e != nil {
			return info, e
		}
		info.addon = info.addon || exists
	}
	if !info.present {
		info.service, e = readKey(root, prefix+serviceKey)
	}
	return info, e
}

func systemLibrary(name string) *syscall.LazyDLL {
	var buf [32768]uint16
	n, _, _ := syscall.NewLazyDLL("kernel32.dll").NewProc("GetSystemDirectoryW").Call(uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)))
	if n == 0 || n >= uintptr(len(buf)) {
		os.Exit(1)
	}
	return syscall.NewLazyDLL(filepath.Join(syscall.UTF16ToString(buf[:n]), name))
}

func alert(message string, warning bool) {
	style := uintptr(0x40)
	if warning {
		style = 0x30
	}
	systemLibrary("user32.dll").NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(wide(message))), uintptr(unsafe.Pointer(wide("轻传安装程序"))), style)
}

func readOnly(file string) (*os.File, error) {
	h, err := syscall.CreateFile(wide(file), syscall.GENERIC_READ, syscall.FILE_SHARE_READ, nil, syscall.OPEN_EXISTING, syscall.FILE_FLAG_OPEN_REPARSE_POINT, 0)
	if err != nil {
		return nil, err
	}
	return os.NewFile(uintptr(h), file), nil
}

// SHELLEXECUTEINFOW, Windows x64. Leave UAC entirely to the selected Inno wizard.
type shellInfo struct {
	size, mask                    uint32
	hwnd                          uintptr
	verb, file, params, directory *uint16
	show                          int32
	instance, idList              uintptr
	class                         *uint16
	key                           uintptr
	hotKey                        uint32
	icon                          uintptr
	process                       syscall.Handle
}

func startWizard(path string, args []string) (int, error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	ole := systemLibrary("ole32.dll")
	hr, _, _ := ole.NewProc("CoInitializeEx").Call(0, 6)
	if int32(hr) >= 0 {
		defer ole.NewProc("CoUninitialize").Call()
	}
	const noCloseProcess = 0x40
	const noAsync = 0x100
	const noErrorUI = 0x400
	var params []string
	for _, s := range args {
		params = append(params, syscall.EscapeArg(s))
	}
	s := shellInfo{mask: noCloseProcess | noAsync | noErrorUI, verb: wide("open"), file: wide(path), directory: wide(filepath.Dir(path)), params: wide(strings.Join(params, " ")), show: 1}
	s.size = uint32(unsafe.Sizeof(s))
	ok, _, err := systemLibrary("shell32.dll").NewProc("ShellExecuteExW").Call(uintptr(unsafe.Pointer(&s)))
	runtime.KeepAlive(&s)
	if ok == 0 {
		if err == syscall.Errno(1223) {
			return 2, nil
		}
		return 1, errors.New("Windows 未能启动轻传安装程序。请检查系统提示。")
	}
	if s.process == 0 {
		return 1, errors.New("无法确认安装程序状态。")
	}
	defer syscall.CloseHandle(s.process)
	ev, err := syscall.WaitForSingleObject(s.process, syscall.INFINITE)
	if err != nil || ev != syscall.WAIT_OBJECT_0 {
		return 1, errors.New("无法确认安装结果。")
	}
	var code uint32
	if syscall.GetExitCodeProcess(s.process, &code) != nil {
		return 1, errors.New("读取安装结果失败。")
	}
	return int(code), nil
}

func run() int {
	if len(os.Args) == 2 && strings.EqualFold(os.Args[1], "/SOURCE") {
		me, err := os.Executable()
		if err != nil || saveNew(filepath.Join(filepath.Dir(me), "QingDrop-"+version+"-source.zip"), sourceCode) != nil {
			return 1
		}
		return 0
	}
	args, quiet, err := parameters(os.Args[1:])
	if err != nil {
		alert(err.Error(), true)
		return 1
	}
	state, e := detect(syscall.HKEY_LOCAL_MACHINE, "")
	if e != nil {
		if !quiet {
			alert("无法确认现有安装信息。为保护原版，已停止安装。", true)
		}
		return 1
	}
	route, msg := pick(state, version)
	if route == stop || route == alreadyInstalled {
		if !quiet {
			alert(msg, route == stop)
		}
		if route == alreadyInstalled {
			return 0
		}
		return 1
	}
	data, digest := fullSetup, fullSHA
	if route == compare {
		data, digest = compareSetup, compareSHA
	}
	code, err := install(data, digest, args, readOnly, startWizard)
	if err != nil && !quiet {
		alert(err.Error(), true)
	}
	return code
}
func main() { os.Exit(run()) }
