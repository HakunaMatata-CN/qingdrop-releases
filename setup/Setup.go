// SPDX-License-Identifier: GPL-2.0-only
// Packaging only. Neither desktop program, its settings nor any drivers are
// modified by this launcher. All setup operations remain with Inno Setup.
package main

import (
	"crypto/sha256"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

type installed struct {
	present, addon, service bool
	name, vendor, version   string
}
type choice int

const (
	stop choice = iota
	full
	compare
	alreadyInstalled
)

func parseVersion(s string) ([3]uint16, bool) {
	var v [3]uint16
	parts := strings.Split(s, ".")
	if len(parts) != 3 {
		return v, false
	}
	for i, x := range parts {
		n, e := strconv.ParseUint(x, 10, 16)
		if e != nil || strconv.FormatUint(n, 10) != x {
			return v, false
		}
		v[i] = uint16(n)
	}
	return v, true
}

func pick(s installed, want string) (choice, string) {
	invalid := "检测到不完整或无法识别的安装记录。为保护已有文件，安装已停止。请先修复原有安装。"
	target, ok := parseVersion(want)
	if !ok {
		return stop, "安装包版本信息不完整。"
	}
	if !s.present {
		if s.addon || s.service {
			return stop, invalid
		}
		return full, ""
	}
	name := strings.ToLower(s.name)
	if (name == "nekodrop" || strings.HasPrefix(name, "nekodrop ")) && !strings.Contains(name, "qingdrop") && !strings.Contains(name, "轻传") && strings.EqualFold(s.vendor, "nekodrop project") {
		if s.version != want {
			return stop, "已安装的 NekoDrop 版本与轻传 " + want + " 不匹配。请使用与原版同版本的轻传安装包。原版未作改动。"
		}
		if s.addon {
			return alreadyInstalled, "已检测到轻传对照版。请从开始菜单打开「轻传（对照测试）」。如要重新安装，请先卸载原有对照版。"
		}
		return compare, ""
	}
	if (name == "轻传 qingdrop" || strings.HasPrefix(name, "轻传 qingdrop ")) && s.vendor == "QingDrop (unofficial NekoDrop UI)" && !s.addon {
		current, ok := parseVersion(s.version)
		if !ok {
			return stop, invalid
		}
		for i, n := range current {
			if n > target[i] {
				return stop, "已经安装了较新版本的轻传，无需安装旧版本。"
			}
			if n < target[i] {
				break
			}
		}
		return full, ""
	}
	return stop, invalid
}

func parameters(args []string) ([]string, bool, error) {
	var allowed []string
	silent := false
	language := false
	for _, s := range args {
		switch strings.ToUpper(s) {
		case "/SILENT", "/VERYSILENT":
			silent = true
		case "/NORESTART", "/SHOWAPP", "/SUPPRESSMSGBOXES", "/SP-":
		case "/LANG=ZH", "/LANG=EN":
			language = true
		default:
			return nil, false, errors.New("无法识别安装参数。请直接双击轻传安装程序。")
		}
		allowed = append(allowed, s)
	}
	if !language {
		allowed = append(allowed, "/LANG=zh")
	}
	return allowed, silent, nil
}

func saveNew(file string, bytes string) error {
	f, err := os.OpenFile(file, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return err
	}
	_, err = io.WriteString(f, bytes)
	end := f.Close()
	if err == nil {
		err = end
	}
	if err != nil {
		os.Remove(file)
	}
	return err
}

type pinFile func(string) (*os.File, error)
type startFile func(string, []string) (int, error)

func install(data, digest string, args []string, pin pinFile, start startFile) (int, error) {
	dir, e := os.MkdirTemp("", "QingDrop-")
	if e != nil {
		return 1, errors.New("无法创建临时安装目录。请检查剩余空间。")
	}
	defer os.Remove(dir)
	path := filepath.Join(dir, "QingDropSetup.exe")
	if err := saveNew(path, data); err != nil {
		return 1, errors.New("无法写入安装程序。请检查磁盘空间和临时目录权限。")
	}
	defer os.Remove(path)
	f, err := pin(path)
	if err != nil {
		return 1, errors.New("无法读取安装程序。请重新下载轻传。")
	}
	defer f.Close()
	h := sha256.New()
	n, err := io.Copy(h, f)
	if err != nil || n != int64(len(data)) || fmt.Sprintf("%x", h.Sum(nil)) != digest {
		return 1, errors.New("安装文件校验失败，请重新下载轻传。")
	}
	return start(path, args)
}
