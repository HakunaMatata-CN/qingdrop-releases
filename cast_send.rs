// SPDX-License-Identifier: GPL-2.0-only
// QingDrop, 2026-12-27. QingCast-style send controls for the upstream GPUI engine.
// A selection is intentionally separate from the command that sends the current batch.
use super::*;
use desk::tr;
use live::Action;
use nearby::field;
use serde_json::{Value, json};

const ROW: f32 = 40.;
const VISIBLE: f32 = ROW * 3.;
const PAYLOAD_H: f32 = 152.;
const BASE: usize = 240_000;

fn eligible(p: &Value) -> bool {
    !field(p, "id").is_empty() && p["forAsk"] != true && p["ask"].is_null()
        && p["stale"] != true && p["unsupported"] != true && p["presence"] != "offline"
}
fn ready(p: &Value) -> bool {
    eligible(p) && p["busy"] != true && p["canCancel"] != true
}
// Tie the selection to the discovery epoch. Never use a changing row number or display name.
fn selection(p: &Value) -> String {
    json!([p["protocol"], p["id"], p["generation"]]).to_string()
}
fn resolve<'a>(devices: &'a [Value], key: Option<&str>) -> Option<(usize, &'a Value)> {
    let key = key?;
    devices.iter().enumerate().find(|(_, p)| eligible(p) && selection(p) == key)
}
fn title(p: &Value) -> String {
    [field(p,"name"), field(p,"model"), field(p,"address")]
        .into_iter().find(|name| !name.trim().is_empty())
        .unwrap_or(tr("未知设备","Unknown device")).to_owned()
}
fn route(p: &Value) -> String {
    let caption = field(p, "protocolLabel");
    if !caption.is_empty() { return caption.to_owned(); }
    let id = field(p, "protocol");
    if id.is_empty() { "—".to_owned() } else { id.to_owned() }
}
fn active(p: &Value) -> bool {
    p["canCancel"] == true && p["ask"].is_null()
}
fn cancel_target(p: &Value) -> String {
    p["rawId"].as_str().unwrap_or_else(|| field(p,"id")).to_owned()
}
fn file_label(path: &str) -> String {
    if TransferHistory::is_web_url(path) {
        return TransferHistory::short_url_label(path);
    }
    path.trim_end_matches(['\\','/']).rsplit(['\\','/']).next()
        .filter(|s| !s.is_empty()).unwrap_or(path).to_owned()
}
// The desktop engine encodes one payload as either "urls" or "files".
fn mixed_batch(files: &[String]) -> bool {
    let Some((first, rest)) = files.split_first() else { return false };
    let links = TransferHistory::is_web_url(first);
    rest.iter().any(|path| TransferHistory::is_web_url(path) != links)
}
fn reveal(offset: f32, row: usize) -> f32 {
    let start = row as f32 * ROW;
    offset.min(start).max(start + ROW - VISIBLE).max(0.)
}
fn status_line(p: &Value) -> String {
    if p["stale"] == true || p["presence"] == "offline" {
        return tr("设备已离线","Offline").to_owned();
    }
    nearby::peer_status(p).into_owned()
}
fn banner_text(a: &Value) -> String {
    let names = |k: &str| a[k].as_array().into_iter().flatten()
        .filter_map(|v| v.as_str()).collect::<Vec<_>>().join(&L::t("what.join"));
    let count = a["pendingCount"].as_u64().unwrap_or_default();
    let sec = a["seconds"].as_u64().unwrap_or_default();
    let sent = a["dispatchedCount"].as_u64().unwrap_or_default();
    let pending = names("pendingNames");
    let message = match field(a, "phase") {
        "waiting" if sent > 0 => L::f("def.waitingPartial",&[&sent,&count,&sec,&pending]),
        "waiting" => L::f("def.waiting",&[&count,&sec,&pending]),
        "timeout" => L::f("def.timeout",&[&pending]),
        _ => return names("reasons"),
    };
    let reasons = names("reasons");
    if reasons.is_empty() { message } else { format!("{reasons} · {message}") }
}

impl Ui {
    fn cast_submit(&mut self, cx: &mut Context<Self>) {
        if self.state.files.is_empty() || self.links_ui.open() || self.plugin_peer.is_some()
            || mixed_batch(&self.state.files) {
            return;
        }
        let Some((_, peer)) = resolve(&self.state.devices, self.desk.selected.as_deref())
            .filter(|(_, peer)| ready(peer)) else { return };
        // Folders can still arrive by drop or paste. Check only on submission.
        if let Some(folder) = self.state.files.iter().find(|path|
            !TransferHistory::is_web_url(path) && std::path::Path::new(path).is_dir()
        ) {
            let title = L::t("send.folderTitle");
            let lead = L::f("send.folderLead", &[&file_label(folder)]);
            let help = tr("请移除文件夹，选择其中的文件后再发送。",
                "Remove the folder and select the files inside it.");
            cx.spawn(async move |_, _| {
                rfd::AsyncMessageDialog::new().set_title(title)
                    .set_description(format!("{lead}\n{help}")).show().await;
            }).detach();
            return;
        }
        if peer["suggested"] == true {
            let raw = peer.clone();
            self.link_from(&raw, cx);
        } else if let Some(group) = peer["group"].as_str().map(str::to_owned) {
            self.link_send(group, Some(self.state.files.clone()));
        } else {
            self.dispatch(Action::Transfer("send_to_devices", json!({"deviceIds":[peer["id"]]})));
        }
    }

    pub(super) fn cast_send_keys(&mut self, e: &KeyDownEvent, _: &mut Window, cx: &mut Context<Self>) {
        if e.keystroke.modifiers.control || e.keystroke.modifiers.alt
            || self.plugin_peer.is_some() || self.links_ui.open() { return; }
        let devices = &self.state.devices;
        let selected = resolve(devices, self.desk.selected.as_deref()).map(|(i,_)|i);
        let next = match e.keystroke.key.as_str() {
            "down" => (selected.map_or(0, |i|i+1)..devices.len()).find(|&i| ready(&devices[i])),
            "up" => (0..selected.unwrap_or(devices.len())).rev().find(|&i| ready(&devices[i])),
            "enter" => {
                if !e.is_held { self.cast_submit(cx); }
                cx.stop_propagation();
                cx.notify();
                return;
            }
            _ => return,
        };
        if let Some(i) = next {
            self.desk.selected = Some(selection(&devices[i]));
            self.peer_glide = Default::default();
            let offset = reveal(-f32::from(self.peers.offset().y), i);
            self.peers.set_offset(point(px(0.),px(-offset)));
            cx.notify();
        }
        cx.stop_propagation();
    }

    fn cast_refresh(&mut self, cx: &mut Context<Self>) {
        if self.desk.search.is_some() { return; }
        // Reassert the panel's discovery request. No protocol is turned on here.
        self.dispatch(Action::Look(true, true));
        self.dispatch(Action::Foreground(true));
        self.desk.search = Some(Instant::now());
        cx.spawn(async move |weak,cx| {
            cx.background_executor().timer(std::time::Duration::from_millis(1600)).await;
            let _ = weak.update(cx, |ui,cx| { ui.desk.search = None; cx.notify(); });
        }).detach();
    }

    fn cast_payload(&self, mut d: Div, y: f32, mixed: bool, cx: &mut Context<Self>) -> (Div, f32) {
        let files = &self.state.files;
        let count = files.len();
        let extra = if mixed { 24. } else { 0. };
        // Reserve the same two rows before and after a drop. Neither the chosen
        // recipient nor the send button moves under the pointer as files arrive.
        let h = PAYLOAD_H + extra;
        d = d.child(desk::card(y,h))
            .child(desk::heading(36., y+33., 88., tr("发送内容","Send")))
            .child(click(desk::btn(240.,y+16.,128.,tr("粘贴","Paste"),false),
                BASE,cx,|s,_,_|s.paste()))
            .child(click(desk::btn(376.,y+16.,128.,tr("选择文件","Choose files"),count==0),
                BASE+2,cx,|s,_,_|s.pick(None)));
        if count == 0 {
            let drop=at(36.,y+60.,468.,76.).rounded(px(8.)).bg(rgb(PANEL))
                .border_1().border_color(desk::tone(0xcfd8e2,0x44505e))
                .hover(|s|s.bg(desk::tone(0xffffff,0x364b63)).border_color(rgb(TEAL)))
                .child(icon(234.,23.,"\u{e898}",20.,TEAL))
                .child(center(234.,52.,448.,tr("拖入文件，或按 Ctrl + V 粘贴文件或链接",
                    "Drop files here or press Ctrl + V to paste files or links"),13.,SUB));
            return (d.child(press(drop,BASE+11,cx,|s,_,_|s.pick(None))),h);
        }
        if mixed {
            d = d.child(txt(36.,y+70.,468.,
                tr("文件和链接需分开发送，请先移除其中一类。","Send files and links separately. Remove one type to continue."),
                12.,RED));
        }
        d = d.child(txt(122.,y+33.,64.,if L::code().starts_with("zh") {format!("{count} 项")}else{format!("{count} items")},11.,SUB))
            .child(click(txt(189.,y+33.,54.,tr("清空","Clear all"),12.,TEAL),BASE+3,cx,|s,_,_|{
                if s.demo {s.state.files.clear()} else {s.dispatch(Action::Clear)}
            }))
            .child(desk::line(36.,y+60.+extra,468.));
        let mut queue = div().relative().w(px(468.)).h(px(count as f32*40.)).flex_shrink_0();
        for (i,path) in files.iter().enumerate() {
            let file = path.clone();
            let tip = path.clone();
            let url = TransferHistory::is_web_url(path);
            let name = file_label(path);
            let row = at(0.,i as f32*40.,468.,40.)
                .child(at(0.,6.,28.,28.).rounded(px(7.)).bg(rgb(TINT))
                    .child(icon(14.,14.,if url {"\u{e71b}"}else{"\u{e8a5}"},15.,TEAL)))
                .child(txt(38.,20.,390.,name,13.,INK).id(("cast-file-name",i))
                    .tooltip(move |_,cx| cx.new(|_|plugin_views::BarTip(tip.clone())).into()))
                .child(at(436.,4.,32.,32.).id(("cast-file-remove",i))
                    .cursor_pointer().rounded(px(6.)).hover(|s|s.bg(rgb(TINT)))
                    .child(icon(16.,16.,"\u{e711}",11.,SUB))
                    .on_click(cx.listener(move |s,_,_,cx|{
                        if s.demo {s.state.files.retain(|v|v!=&file)} else {
                            s.dispatch(Action::Unstage(file.clone()))
                        }
                        cx.stop_propagation();
                        cx.notify();
                    })));
            queue = queue.child(row);
        }
        (d.child(at(36.,y+62.+extra,468.,h-72.-extra).id("cast-files").overflow_y_scroll().child(queue)),h)
    }

    fn cast_recipient_table(&self, mut d: Div, y: f32, cx: &mut Context<Self>) -> Div {
        let peers = &self.state.devices;
        d = d.child(desk::card(y,194.))
            .child(desk::heading(36.,y+31.,88.,tr("接收设备","Recipients")))
            .child(press(at(126.,y+16.,103.,30.).rounded(px(6.)).hover(|s|s.bg(rgb(TINT)))
                .child(center(43.,15.,82.,tr("附近设备","Nearby"),13.,TEAL))
                .child(icon(89.,15.,"\u{e76c}",10.,TEAL)),
                112022,cx,|s,w,cx|s.desk_switch(false,true,w,cx)))
            .child(click(desk::btn(240.,y+14.,128.,tr("关联设备","Linked devices"),false),
                BASE+4,cx,|s,_,_|s.links_ui.home()))
            .child(at(36.,y+56.,468.,122.).rounded(px(8.)).bg(rgb(CARD))
                .border_1().border_color(desk::tone(0xcfd8e2,0x44505e)));
        if self.desk.search.is_some() {
            d=d.child(desk::disabled(376.,y+14.,128.,tr("搜索中…","Searching…")));
        } else {
            d=d.child(click(desk::btn(376.,y+14.,128.,tr("搜索设备","Search devices"),false),
                BASE+5,cx,|s,_,cx|s.cast_refresh(cx)));
        }
        if peers.is_empty() {
            let text = if self.desk.search.is_some() {
                tr("正在搜索附近设备…","Looking for nearby devices…")
            } else {tr("暂无设备","No devices found")};
            return d.child(icon(270.,y+87.,"\u{e772}",22.,TEAL))
                .child(center(270.,y+117.,446.,text,14.,INK))
                .child(center(270.,y+142.,446.,tr("请检查对方设备是否已开启接收",
                    "Check that receiving is enabled on the other device"),12.,SUB));
        }
        let mut list = div().relative().w(px(466.)).h(px(ROW * peers.len() as f32)).flex_shrink_0();
        for (i,p) in peers.iter().enumerate() {
            let name = title(p);
            let route = route(p);
            let ask=&p["ask"];
            let rid=field(ask,"id");
            let incoming=!rid.is_empty();
            let waiting=incoming && ask["receiving"]!=true;
            let selected=self.desk.selected.as_deref()==Some(selection(p).as_str());
            let allowed=ready(p);
            let pinned=p["isDefault"]==true;
            let cue=active(p) || incoming || p["state"]=="failed" || p["unsupported"]==true
                || p["stale"]==true || p["presence"]=="offline" || p["state"]=="sent"
                || p["state"]=="declined" || p["state"]=="partial" || p["state"]=="cancelled";
            let selected_color=if selected {TEAL}else{INK};
            let status=status_line(p);
            let tone=if p["state"]=="sent"{GREEN}else if p["state"]=="failed" || p["unsupported"]==true{RED}else{SUB};
            let glyph=match field(p,"deviceKind") {
                "laptop"=>"\u{e7f8}", "desktop"=>"\u{e7f4}",
                "tablet"=>"\u{e70a}", _=>"\u{e8ea}",
            };
            let start=if pinned {64.}else{46.};
            let mut row = at(0.,ROW*i as f32,466.,ROW).rounded(px(7.))
                .when(selected,|s|s.bg(desk::tone(0xcedcea,0x364b63)))
                .when(waiting,|s|s.bg(rgb(TINT)))
                .when(allowed && !selected,|s|s.hover(|h|h.bg(desk::tone(0xffffff,0x364b63))))
                .child(at(8.,6.,28.,28.).rounded(px(7.)).bg(rgb(if selected {TEAL}else{PANEL}))
                    .child(icon(14.,14.,if selected {"\u{e73e}"}else{glyph},15.,
                        if selected {ON_ACCENT}else if allowed {TEAL}else{SUB})))
                .when(pinned,|s|s.child(icon(51.,20.,"\u{e735}",11.,TEAL)))
                .child(txt(start,if cue {11.}else{20.},289.-start,name.clone(),14.,
                    if allowed || active(p) || incoming {selected_color}else{SUB}))
                .when(cue, |s|s.child(txt(start,29.,289.-start,status.clone(),11.,tone)));
            if waiting {
                row=row.child(self.answer(i,rid,true,305.,7.,71.,1.,cx))
                    .child(self.answer(i,rid,false,383.,7.,73.,1.,cx));
            } else if active(p) || incoming {
                let pct=if incoming {&ask["progress"]}else{&p["progress"]};
                let pct=pct.as_f64().unwrap_or(0.).clamp(0.,1.) as f32;
                let width=if active(p) {65.}else{146.};
                row=row.child(txt(302.,13.,width,route.clone(),11.,SUB))
                    .child(at(302.,27.,width,4.).rounded_full().bg(rgb(EDGE))
                        .child(at(0.,0.,width*pct,4.).bg(rgb(TEAL)).rounded_full()));
                if active(p) {
                    let id=cancel_target(p);
                    let text=if p["confirmCancel"]==true {tr("确认取消","Confirm")}else{tr("取消发送","Cancel")};
                    row=row.child(click(button(376.,7.,80.,26.,text,false),BASE+100+i,cx,move|s,_,_|{
                        s.dispatch(Action::Transfer("arm_or_cancel_transfer",json!({"deviceId":id})))
                    }));
                }
            } else {
                row=row.child(txt(302.,20.,148.,route.clone(),12.,if selected {TEAL}else{SUB}).justify_end());
            }
            if !allowed {
                list=list.child(row);
                continue;
            }
            let token=selection(p);
            let group=p["group"].as_str().map(str::to_owned);
            let protocol=field(p,"protocol").to_owned();
            let id=field(p,"id").to_owned();
            let tip=format!("{name} · {route}");
            let row=row.id(("cast-peer",i)).cursor_pointer()
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into())
                .on_click(cx.listener(move|s,_,_,cx|{
                    s.desk.selected=Some(token.clone());
                    cx.notify();
                }))
                .on_mouse_down(MouseButton::Right,cx.listener(move|s,e:&MouseDownEvent,_,cx|{
                    if let Some(group)=&group {s.edit_group(group,cx);}
                    else {s.plugin_peer=Some((protocol.clone(),id.clone(),e.position.x.into(),e.position.y.into()));}
                    cx.stop_propagation();
                    cx.notify();
                }));
            list=list.child(row);
        }
        d=d.child(at(37.,y+57.,466.,VISIBLE).id("cast-recipients").track_scroll(&self.peers)
            .overflow_y_scroll().child(list.on_scroll_wheel(cx.listener(Self::wheel_peer))));
        if peers.len() as f32 * ROW > VISIBLE {
            let full=ROW*peers.len() as f32;
            let thumb=(VISIBLE*VISIBLE/full).max(14.);
            let offset=(-f32::from(self.peers.offset().y)/(full-VISIBLE)).clamp(0.,1.);
            d=d.child(at(497.,y+57.+offset*(VISIBLE-thumb),3.,thumb).rounded_full().bg(rgb(SUB)).opacity(0.46));
        }
        d
    }

    pub(super) fn cast_send(&mut self, _win: &mut Window, cx: &mut Context<Self>) -> (Div,f32) {
        let mut d=div().relative().w(px(540.)).flex_shrink_0();
        let mut y=0.;
        let auto=&self.state.default_dispatch;
        if self.page==Send && !auto.is_null() {
            let waiting=auto["phase"]=="waiting";
            let text=banner_text(auto);
            let tip=text.clone();
            d=d.child(desk::card(y,56.))
                .child(txt(36.,y+28.,330.,text,12.,INK).id("cast-dispatch")
                    .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into()))
                .child(click(desk::btn(376.,y+11.,128.,if waiting{tr("停止等待","Stop waiting")}else{tr("关闭","Dismiss")},false),
                    BASE+6,cx,|s,_,_|s.dispatch(Action::Transfer("dismiss_default_dispatch", Value::Null))));
            y+=68.;
        }
        let mixed=mixed_batch(&self.state.files);
        let (mut d,payload_height)=self.cast_payload(d,y,mixed,cx);
        y+=payload_height+12.;
        let selected=resolve(&self.state.devices,self.desk.selected.as_deref()).map(|(_,p)|p);
        if selected.is_none() {self.desk.selected=None;}
        d=self.cast_recipient_table(d,y,cx);
        y+=194.+12.;
        let choice=selected.filter(|p|ready(p));
        let has_files=!self.state.files.is_empty();
        let transfer=selected.filter(|p|active(p)).or_else(||self.state.devices.iter().find(|p|active(p)));
        let summary=selected.or(transfer);
        let hint=self.main_hint();
        let (headline,detail,tone)=if let Some(p)=summary {
            let mut detail=status_line(p);
            if detail==route(p) {detail.clear();}
            if p["suggested"]==true {
                detail=tr("需先确认设备关联","Confirm the device link first").to_owned();
            }
            (title(p),detail,if p["state"]=="failed"{RED}else if p["state"]=="sent"{GREEN}else{SUB})
        }else if let Some(hint)=hint {
            hint
        }else{
            let next=if has_files {tr("请选择接收设备","Choose a recipient")}
                else {tr("添加文件或链接后选择接收设备","Add files or links and choose a recipient")};
            (next.to_owned(),String::new(),SUB)
        };
        let h=66.;
        let symbol=if summary.is_some() {"\u{e724}"}else{"\u{e946}"};
        let name_tip=headline.clone();
        d=d.child(desk::card(y,h))
            .child(icon(48.,y+33.,symbol,18.,if tone==RED {RED}else{TEAL}))
            .child(txt(68.,y+if detail.is_empty(){33.}else{21.},298.,headline,14.,INK)
                .id("cast-summary")
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(name_tip.clone())).into()));
        if !detail.is_empty() {
            let tip=detail.clone();
            d=d.child(txt(68.,y+45.,298.,detail,12.,tone).id("cast-send-status")
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into()));
        }
        if let Some(p)=summary.filter(|p|active(p)) {
            let id=cancel_target(p);
            let text=if p["confirmCancel"]==true {tr("确认取消","Confirm cancel")}else{tr("取消发送","Cancel send")};
            d=d.child(click(desk::btn(376.,y+16.,128.,text,false),BASE+7,cx,move |s,_,_|{
                s.dispatch(Action::Transfer("arm_or_cancel_transfer",json!({"deviceId":id})))
            }));
        }else if selected.is_some() {
            d=d.child(click(desk::btn(376.,y+16.,128.,tr("取消选择","Deselect"),false),BASE+8,cx,
                |s,_,_|s.desk.selected=None));
        }else{
            d=d.child(click(desk::btn(376.,y+16.,128.,tr("网络设置","Network"),false),BASE+9,cx,|s,w,cx|{
                if s.page==Main {s.navigate(desk::settings_slot("set.tab.network"),w,cx)}else{s.open_tab(Settings,desk::settings_slot("set.tab.network"),cx)}
            }));
        }
        y+=h+12.;
        let caption=if choice.is_some_and(|p|p["suggested"]==true) {tr("确认关联","Review link")}
            else if choice.is_some_and(|p|p["group"].is_string()) {tr("选择传输方式","Choose protocol")}
            else {tr("开始发送","Start sending")};
        if has_files && !mixed && choice.is_some() {
            d=d.child(click(desk::btn(20.,y,500.,caption,true),BASE+10,cx,|s,_,cx|s.cast_submit(cx)));
        }else{
            d=d.child(desk::disabled(20.,y,500.,caption));
        }
        y+=34.;
        (d.h(px(y)),y)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[::core::prelude::v1::test]
    fn qingdrop_reorders_without_retargeting_or_reselecting_new_sessions() {
        let mut peers=vec![json!({"id":"1","name":"Desk","protocol":"mta","generation":"A"}),
            json!({"id":"2","name":"Desk","protocol":"airdrop","generation":"B"})];
        let key=selection(&peers[0]);
        peers.swap(0,1);
        assert_eq!(resolve(&peers,Some(&key)).unwrap().0,1);
        peers[1]["generation"]=json!("C");
        assert!(resolve(&peers,Some(&key)).is_none());
    }
    #[::core::prelude::v1::test]
    fn qingdrop_unavailable_peers_never_enable_send() {
        let original=json!({"id":"peer","protocol":"localsend","generation":"A"});
        assert!(ready(&original));
        for key in ["busy","canCancel","forAsk","stale","unsupported"] {
            let mut p=original.clone();
            p[key]=json!(true);
            assert!(!ready(&p));
        }
        assert!(!ready(&json!({"id":"peer","ask":{"id":"incoming"}})));
        assert!(!ready(&json!({"id":"peer","presence":"offline"})));
        assert_eq!(cancel_target(&json!({"id":"group:abc","rawId":"raw"})),"raw");
    }
    #[::core::prelude::v1::test]
    fn qingdrop_requires_separate_file_and_link_batches() {
        let file=String::from(r"C:\Docs\Plan.pdf");
        let link=String::from("https://example.org/Plan.pdf");
        assert!(!mixed_batch(&[]));
        assert!(!mixed_batch(&[file.clone()]));
        assert!(!mixed_batch(&[link.clone()]));
        assert!(!mixed_batch(&[file.clone(),r"C:\Docs\Notes.txt".into()]));
        assert!(!mixed_batch(&[link.clone(),"http://example.org/2".into()]));
        assert!(mixed_batch(&[file.clone(),link.clone()]));
        assert!(mixed_batch(&[link.clone(),"http://example.org/2".into(),file]));
    }
    #[::core::prelude::v1::test]
    fn qingdrop_card_spacing_and_keyboard_scroll() {
        assert_eq!(PAYLOAD_H+12.+194.+12.+66.+12.+34.,482.);
        assert_eq!(reveal(0.,2),0.);
        assert_eq!(reveal(0.,3),40.);
        assert_eq!(reveal(80.,1),40.);
        assert_eq!(file_label(r"C:\Users\me\Docs\Plan.pdf"),"Plan.pdf");
        assert_eq!(file_label("https://example.org/hello?test=2"),"example.org/hello");
    }
}
