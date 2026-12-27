// SPDX-License-Identifier: GPL-2.0-only
// QingDrop, 2026-12-27. Receive controls for the Qing series desktop panel.
// All mutations use the same settings keys and request actions as upstream.
use super::*;
use desk::{btn, card, glyph, heading, line, tr};
use nekodrop_core::history::TransferRecord;
use nekodrop_core::persistence::qingdrop_default_name;
use nearby::field;
use serde_json::{Value, json};

const BASE: usize = 6_700_000;
const GAP: f32 = 16.;
const IDENTITY_H: f32 = 216.;
const FOLDER_H: f32 = 150.;
const CHANNELS_H: f32 = 116.;
const ROUTE_H: f32 = 54.;

// Explicit mappings are the only settings we may write. Resolve their positions
// against the current upstream preference order, never against a fixed index.
const SWITCHES: &[(&str, &str, &str)] = &[
    ("localsend", "LocalSend", "LocalSendOn"),
    ("quickshare", "Quick Share", "QuickShareOn"),
    ("huaweishare", "Huawei Share", "HuaweiShareOn"),
    ("xiaomi", "Xiaomi Share", "XiaomiShareOn"),
    ("mta", "MTA", "MtaOn"),
    ("mtav1", "MTA v1", "MtaV1On"),
];

fn option(key: &str) -> Option<usize> {
    preferences::KEYS.iter().position(|&k| k == key)
}

fn opted(options: &[bool], key: &str) -> bool {
    option(key).and_then(|i| options.get(i)) == Some(&true)
}

struct Route {
    id: String,
    name: String,
    index: Option<usize>,
    online: bool,
}

fn routes(available: &[&str], active: &[String], plugins: &Value, demo: bool) -> Vec<Route> {
    let mut rows = Vec::new();
    let mut add = |id: &str, name: &str, index: Option<usize>| {
        if id.is_empty() || id == "airdrop" || rows.iter().any(|r: &Route| r.id == id) { return; }
        let online = active.iter().any(|p| p == id || (id == "xiaomi" && p == "xiaomi-lyra"));
        rows.push(Route { id: id.to_owned(), name: name.to_owned(), index, online });
    };
    for &(id, name, key) in SWITCHES {
        if demo || available.contains(&id) { add(id, name, option(key)); }
    }
    for plugin in plugins.as_array().into_iter().flatten() {
        let id = field(plugin, "id");
        if plugin["category"] != "protocol" || id.is_empty() { continue; }
        let name = field(plugin, "name");
        add(&format!("plugin:{id}"), if name.is_empty() { id } else { name }, None);
    }
    // A newly installed built-in may be off and therefore absent from status.
    // A matching upstream switch is a display hint only, never permission to write.
    for &module in available {
        if !matches!(module, "relay" | "appleidplus") && preferences::KEYS.iter().any(|k|
            k.strip_suffix("On").is_some_and(|name| name.eq_ignore_ascii_case(module))) {
            add(module, module, None);
        }
    }
    for protocol in active {
        let id = if protocol == "xiaomi-lyra" { "xiaomi" } else { protocol.as_str() };
        // Only a live protocol or an explicit protocol manifest is evidence
        // for unknown modules. Themes, views and integrations aren't receivers.
        if !id.starts_with("plugin:") || plugins.is_null() {
            let name = SWITCHES.iter().find(|r| r.0 == id).map(|r| r.1).unwrap_or(id);
            add(id, name, None);
        }
    }
    rows
}

pub(super) fn valid_name(draft: &str) -> bool {
    (1..=64).contains(&draft.trim().chars().count())
        && !draft.chars().any(|c| c.is_control() || matches!(c, '\u{fffe}' | '\u{ffff}'))
}

pub(super) fn name_patch(current: &str, draft: &str) -> Option<Value> {
    let name = draft.trim();
    if draft == current || name == current || !valid_name(draft) {
        return None;
    }
    let origin = (name == qingdrop_default_name()).then_some(name);
    Some(json!({"DeviceName":name, "DeviceNameFromPc":origin}))
}

fn offer_detail(ask: &Value) -> String {
    let what = field(ask, "wants");
    let bytes = ask["totalBytes"].as_u64().unwrap_or_default();
    if bytes == 0 {
        what.to_owned()
    } else {
        format!("{}  ·  {}", what, TransferRecord::format_bytes(bytes))
    }
}

fn transfer_bar(ask: &Value) -> Option<f32> {
    if ask["receiving"] != true || ask["receiveProgressKnown"] == false {
        return None;
    }
    ask["progress"].as_f64().map(|p| p.clamp(0., 1.) as f32)
}

impl Ui {
    /// Render every incoming offer separately, including requests from linked
    /// devices. The request id, never the sender's name, identifies the reply.
    fn receive_offers(&self, mut body: Div, mut top: f32, cx: &mut Context<Self>) -> (Div, f32) {
        for (i, peer) in self.state.devices.iter().enumerate() {
            let ask = &peer["ask"];
            let request = field(ask, "id");
            if request.is_empty() {
                continue;
            }
            let sender = match field(ask, "sender") {
                "" => field(peer, "name"),
                name => name,
            };
            let source = match field(peer, "protocolLabel") {
                "" => sender.to_owned(),
                protocol => format!("{sender}  ·  {protocol}"),
            };
            let receiving = ask["receiving"] == true;

            let detail = offer_detail(ask);
            let bar = transfer_bar(ask);
            let h = if bar.is_some() { 96. } else { 82. };
            body = body.child(card(top, h))
                .child(crate::cast_send::peer_art(peer, 41., top + 16., 75., 50.))
                .child(strong(txt(126., top + 29., 364., source, 15., INK)))
                .child(txt(126., top + 54., 364., detail.clone(), 13., SUB)
                    .id(("receive-detail", i))
                    .tooltip(move |_, cx| cx.new(|_| plugin_views::BarTip(detail.clone())).into()));
            if receiving {
                let status = field(ask, "status").to_owned();
                body = body.child(numeric(txt(498., top + 41., 196., status, 13., TEAL).justify_end()));
                if let Some(pct) = bar {
                    body = body.child(at(42., top + 76., 652., 5.).rounded_full().bg(rgb(EDGE))
                        .child(at(0., 0., 652. * pct, 5.).rounded_full().bg(rgb(TEAL))));
                }
            } else {
                for (accept, x) in [(false, 500.), (true, 602.)] {
                    let request_id = request.to_owned();
                    let title = if accept { tr("接收", "Accept") } else { tr("拒绝", "Decline") };
                    body = body.child(click(btn(x, top + 23., 92., title, accept),
                        BASE + 100 + 2 * i + usize::from(accept), cx, move |s, _, _| {
                            if s.demo {
                                s.fixture(if accept { 1 } else { 2 });
                            } else {
                                s.dispatch(live::Action::Transfer("answer_request",
                                    json!({"requestId":request_id, "accept":accept})));
                            }
                        }));
                }
            }
            top += h + GAP;
        }
        (body, top)
    }

    pub(super) fn receive_rename(&mut self, w: &mut Window, cx: &mut Context<Self>) {
        self.edit.init(cx, self.name.clone());
        self.edit.limit = Some(64);
        self.desk.rename = true;
        self.scroll.set_offset(point(px(0.), px(0.)));
        self.glide = Default::default();
        if let Some(focus) = &self.edit.focus { w.focus(focus); }
    }

    fn receive_editor(&self, body: Div, cx: &mut Context<Self>) -> (Div, f32) {
        if !self.desk.rename || self.edit.focus.is_none() { return (body, 0.); }
        let body = body.child(card(0., 78.))
            .child(self.field(42., 21., 350., 36., pages::field_hint("set.name"), cx))
            .child(click(btn(402., 21., 100., tr("恢复默认", "Reset"), false), BASE+23, cx, |s, w, cx| {
                s.edit.init(cx, qingdrop_default_name());
                s.edit.limit = Some(64);
                if let Some(focus) = &s.edit.focus { w.focus(focus); }
            }))
            .child(click(btn(512., 21., 86., tr("取消", "Cancel"), false), BASE, cx, |s, w, _| {
                s.desk.rename = false;
                w.blur();
            }));
        let body = if valid_name(&self.edit.text) {
            body.child(click(btn(608., 21., 86., tr("保存", "Save"), true), BASE+1, cx, |s, w, _| {
                if let Some(patch) = name_patch(&s.name, &s.edit.text) {
                    if s.demo { s.name = s.edit.text.trim().to_owned(); }
                    else { s.dispatch(live::Action::Settings(patch)); }
                }
                s.desk.rename = false;
                w.blur();
            }))
        } else {
            body.child(desk::disabled(608., 21., 86., tr("保存", "Save")))
        };
        (body, 78. + GAP)
    }

    fn receive_identity(&self, body: Div, y: f32, win: &mut Window, cx: &mut Context<Self>) -> Div {
        let allow = opted(&self.options, "Discoverable");
        let air = allow && self.state.airdrop_issue.is_none()
            && matches!(self.state.wifi["radio"].as_str(), Some("on" | "ready"));
        let ready = !self.offline && (self.demo || self.state.protocols.iter().any(|p| p != "airdrop" || air));
        let (status, color) = if self.state.devices.iter().any(|p| p["ask"]["receiving"] == true) {
            (tr("接收中", "Receiving"), GREEN)
        } else if self.state.devices.iter().any(|p| !field(&p["ask"], "id").is_empty()) {
            (tr("待确认", "Pending"), TEAL)
        } else if !self.demo && self.state.version == 0 {
            (tr("准备中", "Starting"), SUB)
        } else if !allow {
            (tr("已暂停", "Paused"), SUB)
        } else if ready {
            (tr("等待接收", "Ready"), GREEN)
        } else {
            (tr("未就绪", "Not ready"), SUB)
        };
        let body = body.child(card(y, IDENTITY_H))
            .child(glyph("recv", 42., y + 27., 21., SUB))
            .child(txt(78., y + 26., 456., tr("允许接收", "Allow receiving"), 15., INK))
            .child(txt(78., y + 50., 456., tr("关闭后，附近设备将无法发现本机。", "Nearby devices cannot find this PC when off."), 13., SUB))
            .child(radar::disc(550., y + 38., 3.5, color))
            .child(txt(560., y + 38., 82., status, 13., SUB))
            .child(click(pages::toggle(656., y + 28., allow, self.still), BASE+22, cx, move |s, _, _| {
                if s.demo {
                    if let Some(enabled) = option("Discoverable").and_then(|i| s.options.get_mut(i)) { *enabled = !allow; }
                } else if s.state.version != 0 && option("Discoverable").is_some_and(|i| i < s.options.len()) {
                    s.dispatch(live::Action::Settings(json!({"Discoverable":!allow})));
                }
            }))
            .child(line(42., y + 75., 652.));
        let auto = matches!(self.state.auto_accept.as_str(), "everyone" | "contacts");
        let help = if self.state.auto_accept == "contacts" {
            tr("自动接收来自联系人的文件。", "Accept incoming files from contacts automatically.")
        } else {
            tr("开启后，接收所有人的文件无需再次确认。", "Accept incoming files from everyone without confirmation.")
        };
        self.receive_air(body, y + 108., win, cx)
            .child(line(42., y + 141., 652.))
            .child(glyph("shield", 42., y + 168., 21., SUB))
            .child(txt(78., y + 167., 550., tr("自动接收", "Auto-accept"), 15., INK))
            .child(txt(78., y + 191., 550., help, 13., SUB))
            .child(click(pages::toggle(656., y + 169., auto, self.still), BASE+6, cx, move |s, w, cx| {
                if s.demo {
                    s.state.auto_accept = if auto { "off" } else { "everyone" }.into();
                } else if auto {
                    s.dispatch(live::Action::Settings(quick::auto_patch(false)));
                } else {
                    confirm::open(cx, w, L::t("recv.autoAcceptAsk"), L::t("dialog.confirm"), |s, _| {
                        s.dispatch(live::Action::Settings(quick::auto_patch(true)));
                    });
                }
            }))
    }

    fn receive_folder(&self, body: Div, y: f32, win: &Window, cx: &mut Context<Self>) -> Div {
        let path = self.folder.clone();
        let folder = wireless::fit(win, &path, 375., 13., FontWeight::NORMAL);
        body.child(card(y, FOLDER_H))
            .child(glyph("folder", 42., y + 27., 21., SUB))
            .child(txt(78., y + 26., 378., tr("保存位置", "Save location"), 15., INK))
            .child(txt(78., y + 50., 378., folder, 13., SUB).id("receive-folder")
                .tooltip(move |_, cx| cx.new(|_| plugin_views::BarTip(path.clone())).into()))
            .child(click(btn(466., y + 20., 116., tr("打开文件夹", "Open folder"), false), BASE+3, cx,
                |s, _, cx| {
                    if !s.demo && std::path::Path::new(&s.folder).is_dir() {
                        cx.open_with_system(s.folder.as_ref())
                    }
                }))
            .child(click(btn(592., y + 20., 102., tr("更改位置", "Change"), false), BASE+4, cx,
                |s, w, cx| {
                    let dialog = rfd::AsyncFileDialog::new().set_directory(&s.folder);
                    pick_path(w, cx, dialog, true, |s, folder, _| {
                        let path = folder.to_string_lossy().into_owned();
                        if s.demo { s.folder = path; }
                        else if path != s.folder { s.dispatch(live::Action::Settings(json!({"SaveFolder":path}))); }
                    });
                }))
            .child(line(42., y + 75., 652.))
            .child(glyph("layer", 42., y + 102., 21., SUB))
            .child(txt(78., y + 101., 550., tr("按文件类型分类", "Sort by file type"), 15., INK))
            .child(txt(78., y + 125., 550., tr("照片、视频和文档将分别保存。", "Save photos, videos and documents separately."), 13., SUB))
            .child(click(pages::toggle(656., y + 103., self.sort, self.still), BASE+5, cx, |s, _, _| {
                if s.demo { s.sort = !s.sort; }
                else { s.dispatch(live::Action::Settings(json!({"SortReceivedFiles":!s.sort}))); }
            }))
    }

    fn receive_air(&self, mut body: Div, cy: f32, win: &mut Window, cx: &mut Context<Self>) -> Div {
        let wifi = &self.state.wifi;
        body = body.child(glyph("wifi", 42., cy - 10., 21., SUB))
            .child(txt(78., cy, 174., tr("AirDrop 可见范围", "AirDrop visibility"), 15., INK));
        if !self.demo && (wifi["lanOnly"] == true || wifi["radio"] == "service_stopped"
            || wifi.is_null() || self.state.airdrop_issue.is_some() || wifi["radio"] == "error") {
            let account = self.state.airdrop_issue.is_some();
            let (message, action, to) = if wifi["lanOnly"] == true {
                (tr("当前仅支持局域网传输", "LAN transfers only").to_owned(), tr("查看硬件", "Hardware"), "set.tab.hardware")
            } else if let Some(key) = self.state.airdrop_issue {
                (L::t(key), tr("检查账号", "Account"), "set.tab.appleid")
            } else if wifi["radio"] == "error" {
                (tr("无线网卡异常", "Wireless adapter error").to_owned(), tr("查看硬件", "Hardware"), "set.tab.hardware")
            } else if self.state.version == 0 {
                return body.child(txt(260., cy, 430., L::t("status.starting"), 12., SUB));
            } else {
                (tr("共享服务可能未启动或不兼容", "Service stopped or incompatible").to_owned(),
                    tr("查看网络", "Network"), "set.tab.network")
            };
            return body.child(txt(260., cy, 294., message.clone(), 13., if account { RED } else { SUB })
                .id("receive-service").tooltip(move |_, cx| cx.new(|_| plugin_views::BarTip(message.clone())).into()))
                .child(click(btn(566., cy - 18., 128., action, false), BASE+7, cx, move |s, w, cx| {
                    s.navigate(desk::settings_slot(to), w, cx)
                }));
        }
        let allow = opted(&self.options, "Discoverable");
        let contacts = self.demo || (opted(&self.options, "AppleIdOn") && self.state.apple_present);
        let mode = if contacts && self.contacts { 1 } else { 2 };
        let status = if !allow { tr("已暂停", "Paused").to_owned() } else { quick::channel_tip(wifi, self.demo) };
        let target = if mode == 1 { 494. } else { 592. };
        let x = motion::slide(win, cx, "receive-air-mode", target, self.still);
        body = body.child(txt(260., cy, 216., status, 13., SUB))
            .child(at(490., cy - 19., 204., 38.).rounded(px(10.)).bg(rgb(BG)).border_1().border_color(rgb(EDGE)))
            .when(allow, |d| d.child(at(x, cy - 15., 98., 30.).rounded(px(7.)).bg(rgb(CARD)).border_1().border_color(rgb(EDGE))));
        for (i, title) in [(1, tr("仅联系人", "Contacts")), (2, tr("所有人", "Everyone"))] {
            let x = 494. + (i - 1) as f32 * 98.;
            let label = desk::segment(x, cy - 15., 98., title, allow && mode == i);
            if !allow {
                body = body.child(label.opacity(0.54));
                continue;
            }
            body = body.child(press(label, BASE+8+i, cx, move |s, w, cx| {
                if i == 1 && !contacts {
                    s.navigate(desk::settings_slot("set.tab.appleid"), w, cx);
                } else if s.demo {
                    s.contacts = i == 1;
                } else if mode != i && opted(&s.options, "Discoverable") {
                    s.dispatch(live::Action::Settings(receive::change(i)));
                }
            }));
        }
        body
    }

    fn receive_channels(&self, body: Div, y: f32, cx: &mut Context<Self>) -> (Div, f32) {
        let routes = routes(&self.state.available, &self.state.protocols,
                            &self.prefs.installed["receivePlugins"], self.demo);
        let count = routes.len();
        let expanded = count != 0 && self.desk.channels;
        let extra = if expanded { count as f32 * ROUTE_H + 48. } else { 0. };
        let h = CHANNELS_H + extra;
        let mut body = body.child(card(y, h))
            .child(glyph("near", 42., y + 18., 21., SUB))
            .child(txt(78., y + 29., 378., tr("接收通道", "Receiving channels"), 15., INK))
            .child(click(btn(566., y + 11., 128., tr("网络设置", "Network"), false), BASE+11, cx,
                |s, w, cx| s.navigate(desk::settings_slot("set.tab.network"), w, cx)))
            .child(line(42., y + 58., 652.))
            .child(txt(78., y + 87., 104., tr("局域网", "LAN"), 15., INK));
        let names: Vec<_> = routes.iter().filter_map(|r| {
            r.index.and_then(|i| self.options.get(i)).copied().unwrap_or(r.online).then_some(r.name.as_str())
        }).collect();
        let summary = if count == 0 { tr("尚未添加传输协议", "No protocols installed").to_owned() }
            else if !opted(&self.options, "Discoverable") { tr("已暂停接收", "Receiving paused").to_owned() }
            else if names.is_empty() { tr("未开启", "Off").to_owned() }
            else { names.join("  ·  ") };
        let label = if count == 0 { tr("添加协议", "Add protocols") }
            else if expanded { tr("收起", "Collapse") } else { tr("管理协议", "Manage") };
        // Keep the full list in the tooltip and in Manage. The collapsed row
        // must also fit long third-party names and the larger font setting.
        let compact = if opted(&self.options, "Discoverable") && !names.is_empty()
            && (names.len() > 2 || summary.chars().map(|c| if c.is_ascii() { 1 } else { 2 }).sum::<usize>() > 23)
        {
            if L::code().starts_with("zh") {
                format!("已开启 {} 种协议", names.len())
            } else if names.len() == 1 {
                "1 protocol enabled".to_owned()
            } else {
                format!("{} protocols enabled", names.len())
            }
        } else { summary.clone() };
        body = body.child(txt(190., y + 87., 366., compact, 13., SUB)
            .id("receive-routes").tooltip(move |_, cx| cx.new(|_| plugin_views::BarTip(summary.clone())).into()))
            .child(click(btn(566., y + 69., 128., label, false), BASE+12, cx, move |s, w, cx| {
                if count == 0 { s.navigate(desk::settings_slot("set.tab.plugins"), w, cx); }
                else { s.desk.channels = !s.desk.channels; }
            }));
        if expanded {
            for (i, route) in routes.into_iter().enumerate() {
                let top = y + CHANNELS_H + i as f32 * ROUTE_H;
                let module = route.id;
                let online = route.online;
                let id = BASE + 100_000 + i;
                body = body.child(line(42., top, 652.));
                let Some(index) = route.index.filter(|&i| i < self.options.len()) else {
                    body = body.child(txt(78., top + 27., 330., route.name, 13., INK))
                        .child(click(btn(566., top + 9., 128., tr("共享设置", "Sharing"), false),
                            id, cx, |s, w, cx| s.navigate(desk::settings_slot("set.tab.mta"), w, cx)));
                    continue;
                };
                let enabled = self.options[index];
                let status = if !enabled { tr("已关闭", "Off") }
                    else if !opted(&self.options, "Discoverable") { tr("已暂停接收", "Receiving paused") }
                    else if module == "mtav1" && self.state.wifi["mode"] == "concurrent" {
                        tr("并发模式下不可用", "Unavailable in concurrent mode")
                    } else if online || self.demo { tr("已就绪", "Ready") } else { tr("未就绪", "Not ready") };
                body = body.child(txt(78., top + 27., 154., route.name, 13., INK))
                    .child(txt(240., top + 27., 396., status, 12., SUB).justify_end())
                    .child(click(pages::toggle(656., top + 17., enabled, self.still), id, cx, move |s, _, _| {
                        if s.demo {
                            if let Some(value) = s.options.get_mut(index) { *value = !enabled; }
                        } else if s.state.available.contains(&module.as_str()) {
                            let mut patch = json!({});
                            patch[preferences::KEYS[index]] = json!(!enabled);
                            s.dispatch(live::Action::Settings(patch));
                        }
                    }));
            }
            body = body.child(click(btn(430., y + h - 44., 128., tr("添加协议", "Add protocols"), false), BASE+20, cx,
                |s, w, cx| s.navigate(desk::settings_slot("set.tab.plugins"), w, cx)))
                .child(click(btn(566., y + h - 44., 128., tr("协议设置", "Details"), false), BASE+21, cx,
                    |s, w, cx| s.navigate(desk::settings_slot("set.tab.mta"), w, cx)));
        }
        (body, y + h)
    }

    fn recent_receipts(&self, mut body: Div, y: f32, cx: &mut Context<Self>) -> (Div, f32) {
        let rows: Vec<_> = self.records.iter().filter(|r| !r.sent).take(2).collect();
        let top = y + 48.;
        let height = 76. * rows.len().max(1) as f32;
        body = body.child(heading(20., y + 26., 320., tr("接收记录", "Recent receipts")))
            .child(click(at(610., y + 9., 106., 34.).rounded(px(8.)).hover(|s| s.bg(rgb(TINT)))
                .child(glyph("history", 8., 8., 18., TEAL))
                .child(txt(35., 17., 70., tr("查看全部", "View all"), 14., TEAL)),
                BASE+24, cx, |s, w, cx| {
                    s.desk_goto(Some(navigation::HISTORY), w, cx);
                    if let Some(pane) = &s.nav.wireless {
                        pane.update(cx, |ui, cx| { ui.tab = 2; cx.notify(); });
                    }
                }))
            .child(card(top, height));
        if rows.is_empty() {
            body = body.child(center(368., top + 38., 550., tr("暂无接收记录", "No files received yet"), 14., SUB));
        }
        for (i, r) in rows.into_iter().enumerate() {
            let line_y = top + 76. * i as f32;
            if i > 0 { body = body.child(line(42., line_y, 652.)); }
            body = body.child(pages::record_badge(r, 42., line_y + 19.))
                .child(txt(96., line_y + 26., 479., r.name.clone(), 15., INK))
                .child(txt(96., line_y + 50., 479., r.detail.clone(), 13., if r.failed { RED } else { SUB }));
            if let Some(stamp) = self.state.history.iter().find(|item| item.id == r.id)
                .and_then(|item| pages::history_stamp(&item.when)) {
                body = body.child(numeric(txt(584., line_y + 38., 110., stamp, 13., SUB).justify_end()));
            }
        }
        (body, top + height)
    }

    pub(super) fn cast_receive(&mut self, win: &mut Window, cx: &mut Context<Self>) -> (Div, f32) {
        // This page uses the upstream service snapshot and plugin manifests.
        // Refresh the protocol list once per settings/plugin change, never per frame.
        let saved = self.state.saved;
        if !self.demo && self.state.version != 0 && self.prefs.installed["receiveRevision"].as_u64() != Some(saved) {
            if let Some(live) = self.live.clone() {
                self.prefs.installed["receiveRevision"] = json!(saved);
                cx.spawn(async move |weak, cx| {
                    let Ok(value) = live.request("installed", Value::Null).await else { return };
                    let plugins: Vec<_> = value["plugins"].as_array().into_iter().flatten()
                        .filter(|p| p["category"] == "protocol")
                        .map(|p| json!({"id":p["id"], "name":p["name"], "category":"protocol"})).collect();
                    let _ = weak.update(cx, |ui, cx| {
                        if ui.state.saved == saved {
                            ui.prefs.installed["receivePlugins"] = Value::Array(plugins);
                            cx.notify();
                        }
                    });
                }).detach();
            }
        }
        let body = div().relative().w(px(736.)).flex_shrink_0();
        let (body, inset) = self.receive_editor(body, cx);
        let (body, top) = self.receive_offers(body, inset, cx);
        let body = self.receive_identity(body, top, win, cx);
        let folder = top + IDENTITY_H + GAP;
        let body = self.receive_folder(body, folder, win, cx);
        let (body, next) = self.recent_receipts(body, folder + FOLDER_H, cx);
        let (body, h) = self.receive_channels(body, next + GAP, cx);
        (body.h(px(h)), h)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[::core::prelude::v1::test]
    fn rename_keeps_the_original_limits_and_name_origin() {
        assert_eq!(name_patch("old", "  新设备  "), Some(json!({"DeviceName":"新设备","DeviceNameFromPc":null})));
        let long = "界".repeat(65);
        for invalid in ["", "    ", "old", "a\nb", "\tname", "a\u{fffe}", "a\u{ffff}", long.as_str()] {
            assert_eq!(name_patch("old", invalid), None);
        }
        assert!(name_patch("", &"界".repeat(64)).is_some());
        assert!(name_patch("", &"🖥".repeat(64)).is_some());
        let default = qingdrop_default_name();
        assert_eq!(name_patch("old", &default), Some(json!({"DeviceName":default,"DeviceNameFromPc":default})));
        assert_eq!(name_patch(&default, &default), None);
    }

    #[::core::prelude::v1::test]
    fn pending_or_indeterminate_receives_never_show_a_fake_percentage() {
        assert_eq!(transfer_bar(&json!({"receiving":false,"progress":0.5})), None);
        assert_eq!(transfer_bar(&json!({"receiving":true,"receiveProgressKnown":false,"progress":0.5})), None);
        assert_eq!(transfer_bar(&json!({"receiving":true,"progress":1.1})), Some(1.));
        assert_eq!(transfer_bar(&json!({"receiving":true,"progress":0.45})), Some(0.45));
    }

    #[::core::prelude::v1::test]
    fn receiver_layout_and_keys_match_the_desktop_contract() {
        assert_eq!(IDENTITY_H + FOLDER_H + GAP + 48. + 2. * 76., 582.);
        assert!(IDENTITY_H + FOLDER_H + 2. * GAP + 96. + 3. <= 586.);
        for &(_, _, key) in SWITCHES {
            assert_eq!(preferences::KEYS[option(key).unwrap()], key);
        }
    }

    #[::core::prelude::v1::test]
    fn new_receivers_never_guess_a_setting_or_duplicate_an_alias() {
        let active = ["airdrop","xiaomi-lyra","future","plugin:new","plugin:other"].map(String::from);
        let plugins = json!([
            {"category":"protocol","id":"new","name":"Future plugin"},
            {"category":"protocol","id":"inactive","name":"Inactive plugin"},
            {"category":"integration","id":"other"}
        ]);
        let list = routes(&["themes","xiaomi"], &active, &plugins, false);
        assert_eq!(list.iter().map(|r|r.id.as_str()).collect::<Vec<_>>(),
                   ["xiaomi","plugin:new","plugin:inactive","future"]);
        assert!(list[0].online && list[0].index == option("XiaomiShareOn"));
        assert_eq!(list[1].name, "Future plugin");
        assert!(!list[2].online);
        assert!(list[1..].iter().all(|r| r.index.is_none()));
        assert!(routes(&[], &["mta".into()], &Value::Null, false)[0].index.is_none());
    }
}
