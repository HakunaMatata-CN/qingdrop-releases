// SPDX-License-Identifier: GPL-2.0-only
// QingDrop, 2026-12-28. QingCast-style send controls for the upstream GPUI engine.
// A selection is intentionally separate from the command that sends the current batch.
use super::*;
use desk::tr;
use live::Action;
use nearby::field;
use serde_json::{Value, json};


const CARD_W: f32 = 222.;
const CARD_H: f32 = 150.;
const COLUMNS: usize = 3;
const ROW: f32 = 162.;
const VISIBLE: f32 = CARD_H;
const PAYLOAD_H: f32 = 282.;
const BASE: usize = 240_000;

// Transparent 2x artwork exported from the approved Feiye design. Keep the
// labels, feedback, controls and hit targets entirely native.
const ART: [&[u8]; 5] = [
    include_bytes!("send_phone.png"), include_bytes!("send_computer.png"),
    include_bytes!("send_tablet.png"), include_bytes!("send_folder.png"),
    include_bytes!("send_zone.png"),
];
fn artwork(index: usize, x: f32, y: f32, w: f32, h: f32) -> Div {
    use std::sync::Arc;
    thread_local! {
        static CACHE: [std::cell::OnceCell<Arc<Image>>; 5] = Default::default();
    }
    let image = CACHE.with(|cache| cache[index].get_or_init(||
        Arc::new(Image::from_bytes(ImageFormat::Png, ART[index].to_vec()))).clone());
    at(x,y,w,h).child(img(image).size_full())
}

pub(super) fn peer_art(p: &Value, x: f32, y: f32, w: f32, h: f32) -> Div {
    let kind=match field(p,"deviceKind") {
        "laptop" | "desktop" | "computer" | "pc" => 1,
        "tablet" | "ipad" => 2,
        "phone" | "mobile" => 0,
        _ => {
            let name=format!("{} {}",field(p,"model"),field(p,"name")).to_ascii_lowercase();
            if name.contains("ipad") || name.contains("tablet") { 2 }
            else if name.contains("macbook") || name.contains("desktop") || name.contains("laptop") { 1 }
            else { 0 }
        }
    };
    artwork(kind,x,y,w,h)
}

fn box_card(y: f32,h: f32) -> Div {
    at(20.,y,696.,h).rounded(px(skin::card_radius(13.))).bg(rgb(CARD))
        .border_1().border_color(rgb(EDGE))
}
fn command(x:f32,y:f32,w:f32,h:f32,name:&'static str,text:&'static str,primary:bool,enabled:bool)->Div{
    let fill=if !enabled {desk::tone(0xdbeafa,0x2c4561)} else {rgb(if primary{TEAL}else{CARD})};
    let c=if !enabled{SUB}else if primary{ON_ACCENT}else{INK};
    let border=if primary{fill}else{rgb(0xd6d6d6)};
    let hover=skin::button_fill(primary,false);
    at(x,y,w,h).rounded(px(skin::button_radius())).bg(fill).border_1().border_color(border)
        .when(enabled,|d|d.hover(move|s|s.bg(hover).border_color(rgb(TEAL))))
        .child(desk::glyph(name,14.,h*0.5-8.,16.,c))
        .child(center((w+24.)*0.5,h*0.5,w-38.,text,14.,c))
}
fn inline(x:f32,y:f32,w:f32,name:&'static str,text:&'static str)->Div{
    at(x,y,w,32.).rounded(px(7.)).bg(gpui::rgba(0)).hover(|s|s.bg(rgb(TINT)))
        .child(desk::glyph(name,9.,8.,16.,TEAL))
        .child(txt(33.,16.,w-37.,text,13.,TEAL))
}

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
    let start = (row / COLUMNS) as f32 * ROW;
    offset.min(start).max(start + CARD_H - VISIBLE).max(0.)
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
            "right" | "down" => (selected.map_or(0, |i|i+1)..devices.len()).find(|&i| ready(&devices[i])),
            "left" | "up" => (0..selected.unwrap_or(devices.len())).rev().find(|&i| ready(&devices[i])),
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
        let files=&self.state.files;
        let count=files.len();
        let zh=L::code().starts_with("zh");
        let h=PAYLOAD_H;
        if count==0 {
            let dark=skin::style().dark;
            let drop=at(20.,y,696.,h).rounded(px(15.))
                .when(dark,|d|d.bg(desk::tone(0xedf6ff,0x24374e)))
                .child(artwork(4,0.,0.,696.,h).opacity(if dark{0.065}else{1.}))
                .child(at(0.,0.,696.,h).rounded(px(15.)).border_2()
                    .border_color(gpui::rgba(0x00000000))
                    .when(dark,|d|d.border_color(desk::tone(0x9cbfe8,0x496e9b)))
                    .hover(|s|s.border_color(rgb(TEAL)))
                    .drag_over::<ExternalPaths>(|s,_,_,_|s.bg(rgb(TINT)).border_color(rgb(TEAL))))
                .child(artwork(3,234.,37.,228.,108.))
                .child(strong(center(348.,164.,620.,tr("拖放文件到这里","Drop files here"),17.,INK)));
            let width=if zh{114.}else{143.};
            d=d.child(press(drop,BASE+11,cx,|s,_,_|s.pick(None)))
                .child(click(command(368.-width-3.,y+195.,width,38.,"folder",tr("选择文件","Choose files"),true,true),
                    BASE+2,cx,|s,_,_|s.pick(None)))
                .child(click(command(377.,y+195.,108.,38.,"paste",tr("粘贴","Paste"),false,true),
                    BASE,cx,|s,_,_|s.paste()));
            return (d,h)
        }
        let units=if zh{format!("{count} 项")}else{format!("{count} items")};
        d=d.child(box_card(y,h))
            .child(desk::heading(42.,y+33.,if zh {78.}else{123.},tr("已选文件","Selected files")))
            .child(txt(if zh{121.}else{173.},y+33.,154.,units,13.,SUB))
            .child(click(inline(331.,y+17.,102.,"close",tr("清空","Clear all")),BASE+3,cx,|s,_,_|{
                if s.demo{s.state.files.clear()}else{s.dispatch(Action::Clear)}
            }))
            .child(click(command(447.,y+15.,105.,36.,"paste",tr("粘贴","Paste"),false,true),
                BASE,cx,|s,_,_|s.paste()))
            .child(click(command(565.,y+15.,129.,36.,"add",tr("添加文件","Add files"),false,true),
                BASE+2,cx,|s,_,_|s.pick(None)));
        let top=if mixed {88.}else{66.};
        if mixed {
            d=d.child(txt(42.,y+69.,652.,tr("文件和链接需分开发送，请先移除其中一类。",
                "Send files and links separately. Remove one type to continue."),13.,RED));
        }
        let mut queue=div().relative().w(px(652.)).h(px(count as f32*50.)).flex_shrink_0();
        for (i,path) in files.iter().enumerate(){
            let file=path.clone();
            let tip=path.clone();
            let url=TransferHistory::is_web_url(path);
            let row=at(0.,i as f32*50.,652.,50.)
                .child(desk::line(0.,0.,652.))
                .child(at(0.,9.,32.,32.).rounded(px(8.)).bg(rgb(TINT))
                    .child(desk::glyph(if url{"link"}else{"file"},7.,7.,18.,TEAL)))
                .child(txt(46.,25.,558.,file_label(path),14.,INK).id(("cast-file-name",i))
                    .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into()))
                .child(at(612.,9.,32.,32.).id(("cast-file-remove",i)).cursor_pointer()
                    .rounded(px(7.)).hover(|s|s.bg(rgb(TINT))).child(desk::glyph("close",8.,8.,16.,SUB))
                    .on_click(cx.listener(move|s,_,_,cx|{
                        if s.demo{s.state.files.retain(|v|v!=&file)}else{s.dispatch(Action::Unstage(file.clone()))}
                        cx.stop_propagation();
                        cx.notify();
                    })));
            queue=queue.child(row);
        }
        (d.child(at(42.,y+top,652.,h-top-10.).id("cast-files").overflow_y_scroll().child(queue)),h)
    }

    fn cast_recipient_table(&self, mut d:Div, y:f32, win:&mut Window, cx:&mut Context<Self>)->Div{
        let peers=&self.state.devices;
        let zh=L::code().starts_with("zh");
        let action=if zh{96.}else{145.};
        let count=peers.len();
        d=d.child(desk::heading(20.,y+39.,if zh{70.}else{97.},tr("接收设备","Recipients")))
            .child(txt(if zh{93.}else{121.},y+40.,60.,count.to_string(),13.,SUB))
            .child(click(inline(708.-2.*action,y+23.,action,"link",tr("关联设备","Linked devices")),
                BASE+4,cx,|s,_,_|s.links_ui.home()));
        if self.desk.search.is_some(){
            d=d.child(inline(716.-action,y+23.,action,"refresh",tr("搜索中…","Searching…")).opacity(0.6));
        }else{
            d=d.child(click(inline(716.-action,y+23.,action,"refresh",tr("重新搜索","Search again")),
                BASE+5,cx,|s,_,cx|s.cast_refresh(cx)));
        }
        let y=y+66.;
        if peers.is_empty(){
            let text=if self.desk.search.is_some(){tr("正在搜索附近设备…","Looking for nearby devices…")}
                else{tr("暂无设备","No devices found")};
            return d.child(box_card(y,VISIBLE))
                .child(desk::glyph("near",353.,y+24.,30.,TEAL))
                .child(strong(center(368.,y+78.,620.,text,15.,INK)))
                .child(center(368.,y+106.,620.,tr("请检查对方设备是否已开启接收",
                    "Check that receiving is enabled on the other device"),13.,SUB));
        }
        let full=ROW*(count.div_ceil(COLUMNS)-1) as f32+CARD_H;
        let mut list=div().relative().w(px(696.)).h(px(full)).flex_shrink_0();
        for (i,p) in peers.iter().enumerate(){
            let name=title(p);
            let route=route(p);
            let ask=&p["ask"];
            let rid=field(ask,"id");
            let incoming=!rid.is_empty();
            let waiting=incoming && ask["receiving"]!=true;
            let token=selection(p);
            let selected=self.desk.selected.as_deref()==Some(token.as_str()) && eligible(p);
            let allowed=ready(p);
            let pinned=p["isDefault"]==true;
            let cue=active(p) || incoming || p["state"]=="failed" || p["unsupported"]==true
                || p["stale"]==true || p["presence"]=="offline" || p["state"]=="sent"
                || p["state"]=="declined" || p["state"]=="partial" || p["state"]=="cancelled";
            let status=status_line(p);
            let tone=if p["state"]=="sent"{GREEN}else if p["state"]=="failed" || p["unsupported"]==true{RED}else{SUB};
            let moving=active(p)||incoming;
            let x=(i%COLUMNS) as f32*237.;
            let top=(i/COLUMNS) as f32*ROW;
            let fade=motion::slide(win,cx,("cast-select",i),if selected{1.}else{0.},self.still).clamp(0.,1.);
            let radius=skin::card_radius(13.);
            let mut row=at(x,top,CARD_W,CARD_H)
                .child(at(0.,0.,CARD_W,CARD_H).rounded(px(radius)).bg(rgb(if waiting{TINT}else{CARD}))
                    .border_1().border_color(rgb(EDGE))
                    .when(allowed,|s|s.hover(|h|h.bg(rgb(TINT)).border_color(rgb(TEAL)))))
                .when(fade>0.001,|row|row.child(at(0.,0.,CARD_W,CARD_H).rounded(px(radius))
                    .bg(desk::tone(0xf3f9ff,0x24374e)).border_2().border_color(rgb(TEAL)).opacity(fade))
                    .child(at(191.,13.,18.,18.).rounded_full().bg(rgb(TEAL)).opacity(fade)
                        .child(desk::glyph("check",3.,3.,12.,ON_ACCENT))))
                .when(pinned,|s|s.child(icon(21.,21.,"\u{e735}",13.,TEAL)))
                .child(if moving{peer_art(p,78.,7.,66.,44.)}else{peer_art(p,63.,17.-2.*fade,96.,64.)})
                .child(strong(center(111.,if moving{65.}else{101.},196.,name.clone(),14.,
                    if allowed || moving {INK}else{SUB})))
                .child(center(111.,if moving{87.}else{124.},196.,
                    if cue&&!status.is_empty(){status.clone()}else{route.clone()},12.5,tone));
            if waiting {
                row=row.child(self.answer(i,rid,true,18.,107.,88.,1.16,cx))
                    .child(self.answer(i,rid,false,116.,107.,88.,1.16,cx));
            } else if moving {
                let pct=if incoming {&ask["progress"]}else{&p["progress"]};
                if let Some(pct)=pct.as_f64().filter(|_| !incoming || ask["receiveProgressKnown"]!=false){
                    let pct=pct.clamp(0.,1.) as f32;
                    row=row.child(at(18.,102.,186.,4.).rounded_full().bg(rgb(EDGE))
                        .child(at(0.,0.,186.*pct,4.).bg(rgb(TEAL)).rounded_full()));
                }
                if active(p) {
                    let id=cancel_target(p);
                    let text=if p["confirmCancel"]==true {tr("确认取消","Confirm")}else{tr("取消发送","Cancel")};
                    row=row.child(click(button(63.,113.,96.,28.,text,false),BASE+100+i,cx,move|s,_,_|{
                        s.dispatch(Action::Transfer("arm_or_cancel_transfer",json!({"deviceId":id})))
                    }));
                }else{
                    row=row.child(center(111.,127.,196.,route.clone(),12.,SUB));
                }
            }
            if !allowed {
                // Consume this drop. It must never land on the page and inherit a different recipient.
                list=list.child(row.id(("cast-blocked",i)).on_drop(cx.listener(|_,_:&ExternalPaths,_,cx|{
                    cx.stop_propagation();
                })));
                continue;
            }
            let group=p["group"].as_str().map(str::to_owned);
            let protocol=field(p,"protocol").to_owned();
            let id=field(p,"id").to_owned();
            let tip=format!("{name} · {route}");
            let drop_token=token.clone();
            let row=row.child(at(0.,0.,CARD_W,CARD_H).rounded(px(radius))
                    .border_2().border_color(gpui::rgba(0))
                    .drag_over::<ExternalPaths>(|s,_,_,_|s.border_color(rgb(TEAL)).bg(gpui::rgba(0x1c70c619))))
                .id(("cast-peer",i)).cursor_pointer()
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into())
                .on_drop(cx.listener(move|s,drop:&ExternalPaths,_,cx|{
                    cx.stop_propagation();
                    let files=Self::paths(drop);
                    if !files.is_empty() && !s.links_ui.open() && s.plugin_peer.is_none()
                        && resolve(&s.state.devices,Some(&drop_token)).is_some_and(|(_,p)|ready(p)) {
                        s.desk.selected=Some(drop_token.clone());
                        s.stage_files(files);
                        cx.notify();
                    }
                }))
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
        d=d.child(at(20.,y,696.,VISIBLE).id("cast-recipients").track_scroll(&self.peers)
            .overflow_y_scroll().child(list.on_scroll_wheel(cx.listener(Self::wheel_peer))));
        if full>VISIBLE {
            let thumb=(VISIBLE*VISIBLE/full).max(14.);
            let offset=(-f32::from(self.peers.offset().y)/(full-VISIBLE)).clamp(0.,1.);
            d=d.child(at(721.,y+offset*(VISIBLE-thumb),3.,thumb).rounded_full().bg(rgb(SUB)).opacity(0.46));
        }
        d
    }

    pub(super) fn cast_send(&mut self, win: &mut Window, cx: &mut Context<Self>) -> (Div,f32) {
        let mut d=div().relative().w(px(736.)).flex_shrink_0();
        let mut y=0.;
        let auto=&self.state.default_dispatch;
        if self.page==Send && !auto.is_null() {
            let waiting=auto["phase"]=="waiting";
            let text=banner_text(auto);
            let tip=text.clone();
            d=d.child(box_card(y,56.))
                .child(txt(40.,y+28.,516.,text,13.,INK).id("cast-dispatch")
                    .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into()))
                .child(click(desk::btn(569.,y+11.,128.,if waiting{tr("停止等待","Stop waiting")}else{tr("关闭","Dismiss")},false),
                    BASE+6,cx,|s,_,_|s.dispatch(Action::Transfer("dismiss_default_dispatch", Value::Null))));
            y+=68.;
        }
        let mixed=mixed_batch(&self.state.files);
        let (mut d,payload_height)=self.cast_payload(d,y,mixed,cx);
        y+=payload_height;
        let selected=resolve(&self.state.devices,self.desk.selected.as_deref()).map(|(_,p)|p);
        if selected.is_none() {self.desk.selected=None;}
        d=self.cast_recipient_table(d,y,win,cx);
        y+=66.+VISIBLE+24.;
        let choice=selected.filter(|p|ready(p));
        let count=self.state.files.len();
        let transfer=selected.filter(|p|active(p)).or_else(||self.state.devices.iter().find(|p|active(p)));
        let summary=selected.or(transfer);
        let hint=self.main_hint();
        let (headline,detail,tone)=if let Some(p)=summary {
            let mut detail=status_line(p);
            if detail==route(p) || ready(p) && p["state"].as_str().is_none_or(|s|s.is_empty()||s=="idle") {detail.clear();}
            if p["suggested"]==true {
                detail=tr("需先确认设备关联","Confirm the device link first").to_owned();
            }
            let text=if active(p){
                let pct=p["progress"].as_f64().map(|n|format!("  ·  {:.0}%",n.clamp(0.,1.)*100.)).unwrap_or_default();
                format!("{} {}{pct}",tr("正在发送至","Sending to"),title(p))
            }else if count>0{format!("{count} {} {}",tr("项  ·  发给","items  ·  To"),title(p))}
            else if detail.is_empty(){tr("尚未选择文件","No files selected").to_owned()}else{title(p)};
            (text,detail,if p["state"]=="failed"{RED}else if p["state"]=="sent"{GREEN}else{SUB})
        }else if let Some(hint)=hint {hint}
        else{
            let next=if count>0{tr("请选择接收设备","Choose a recipient")}
                else{tr("尚未选择文件","No files selected")};
            (next.to_owned(),String::new(),SUB)
        };
        let h=61.;
        let symbol=if summary.is_some_and(active){"send"}else if count>0{"layer"}else{"file"};
        let name_tip=headline.clone();
        d=d.child(desk::line(20.,y,696.))
            .child(desk::glyph(symbol,20.,y+29.,18.,if tone==RED {RED}else{SUB}))
            .child(txt(48.,y+if detail.is_empty(){38.}else{24.},349.,headline,13.5,
                if count>0||!detail.is_empty(){INK}else{SUB}).id("cast-summary")
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(name_tip.clone())).into()));
        if !detail.is_empty() {
            let tip=detail.clone();
            d=d.child(txt(48.,y+48.,349.,detail,12.,tone).id("cast-send-status")
                .tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(tip.clone())).into()));
        }
        if let Some(p)=summary.filter(|p|active(p)) {
            let id=cancel_target(p);
            let text=if p["confirmCancel"]==true {tr("确认取消","Confirm cancel")}else{tr("取消发送","Cancel send")};
            d=d.child(click(command(552.,y+18.,164.,40.,"close",text,false,true),BASE+7,cx,move |s,_,_|{
                s.dispatch(Action::Transfer("arm_or_cancel_transfer",json!({"deviceId":id})))
            }));
        }else{
            if selected.is_some() {
                d=d.child(click(inline(405.,y+22.,112.,"close",tr("取消选择","Deselect")),BASE+8,cx,
                    |s,_,_|s.desk.selected=None));
            }else if self.state.devices.is_empty() {
                d=d.child(click(inline(405.,y+22.,112.,"wifi",tr("网络设置","Network")),BASE+9,cx,|s,w,cx|{
                    s.navigate(desk::settings_slot("set.tab.network"),w,cx)
                }));
            }
            let caption=if choice.is_some_and(|p|p["suggested"]==true) {tr("确认关联","Review link")}
                else if choice.is_some_and(|p|p["group"].is_string()) {tr("选择传输方式","Choose protocol")}
                else {tr("开始发送","Start sending")};
            let enabled=count>0 && !mixed && choice.is_some();
            let width=if L::code().starts_with("zh"){138.}else{175.};
            let send=command(716.-width,y+18.,width,40.,"send",caption,true,enabled);
            if enabled { d=d.child(click(send,BASE+10,cx,|s,_,cx|s.cast_submit(cx))); }
            else {d=d.child(send);}
        }
        y+=h;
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
        assert_eq!(PAYLOAD_H+66.+VISIBLE+24.+61.,583.);
        assert_eq!(reveal(0.,2),0.);
        assert_eq!(reveal(0.,3),162.);
        assert_eq!(reveal(80.,1),0.);
        assert_eq!(reveal(50.,5),162.);
        assert_eq!(reveal(25.,6),324.);
        assert_eq!(CARD_W*COLUMNS as f32+15.*(COLUMNS-1) as f32,696.);
        assert_eq!(file_label(r"C:\Users\me\Docs\Plan.pdf"),"Plan.pdf");
        assert_eq!(file_label("https://example.org/hello?test=2"),"example.org/hello");
    }
}
