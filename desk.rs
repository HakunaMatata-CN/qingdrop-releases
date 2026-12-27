// SPDX-License-Identifier: GPL-2.0-only
// QingDrop 2026-12-27. A separate Windows control surface for NekoDrop's existing
// snapshot + action interface. GPUI linking exception: docs/GPUI.md.
use super::*;
use serde_json::json;

// All panel metrics are device-independent. Window and content scroll separately.
const CAP: f32 = 32.;
const TOP: f32 = CAP + 76.;
const FOOT: f32 = 40.;
const WIDTH: f32 = 540.;
const TAB: f32 = 112.;

// Use a single PNG-backed Windows icon family for GPUI, Explorer and the tray.
// Decode each physical size once. A 16 DIP caption needs a different frame
// than a 40 DIP brand mark, including on monitors with fractional DPI.
fn icon_frame(data: &'static [u8], pixels: u32) -> Option<(u32, &'static [u8])> {
    let count = u16::from_le_bytes(data.get(4..6)?.try_into().ok()?) as usize;
    data.get(6..6+16*count)?.chunks_exact(16).filter_map(|d| {
        let side = if d[0]==0 {256} else {d[0] as u32};
        let len = u32::from_le_bytes(d[8..12].try_into().ok()?) as usize;
        let offset = u32::from_le_bytes(d[12..16].try_into().ok()?) as usize;
        let bytes = data.get(offset..offset.checked_add(len)?)?;
        bytes.starts_with(b"\x89PNG\r\n\x1a\n").then_some((side,bytes))
    }).min_by_key(|&(side,_)| (side.abs_diff(pixels),side<pixels))
}
const ICONS: &[u8] = include_bytes!("../../../../app/assets/nekodrop.ico");
pub(super) fn logo(x:f32, y:f32, size:f32, win:&Window) -> Div {
    use std::{collections::BTreeMap, sync::Arc};
    thread_local! {
        static CACHE: std::cell::RefCell<BTreeMap<u32,Arc<Image>>> = Default::default();
    }
    let scale=win.scale_factor().max(1.);
    let snap=|n:f32| (n*scale).round()/scale;
    let Some((side,png)) = icon_frame(ICONS,(size*scale).round() as u32) else {
        return qingdrop_logo(x,y,size);
    };
    let image=CACHE.with_borrow_mut(|cache|cache.entry(side).or_insert_with(||
        Arc::new(Image::from_bytes(ImageFormat::Png,png.to_vec()))).clone());
    at(snap(x),snap(y),snap(size),snap(size)).child(img(image).size_full())
}

#[derive(Clone, Default)]
pub(super) struct Desk {
    pub(super) control: bool,
    pub(super) receive: bool,
    pub(super) selected: Option<String>,
    pub(super) search: Option<Instant>,
    pub(super) rename: bool,
    pub(super) channels: bool,
    radar: bool,
    last_offer: String,
    transition: Option<Instant>,
}
pub(super) fn tr(zh: &'static str, en: &'static str) -> &'static str {
    if L::code().starts_with("zh") { zh } else { en }
}
pub(super) fn tone(light: u32, dark: u32) -> Rgba {
    gpui::rgb(if skin::style().dark { dark } else { light })
}
pub(super) fn card(y:f32,h:f32) -> Div {
    at(20.,y,500.,h).rounded(px(10.)).bg(rgb(CARD)).border_1().border_color(rgb(EDGE))
}
pub(super) fn heading(x:f32,cy:f32,w:f32,t:impl Into<SharedString>) -> Div {
    strong(txt(x,cy,w,t,16.,INK))
}
pub(super) fn line(x:f32,y:f32,w:f32) -> Div {
    at(x,y,w,1.).bg(tone(0xcfd8e2,0x44505e))
}
pub(super) fn btn(x:f32,y:f32,w:f32,t:impl Into<SharedString>,primary:bool) -> Div {
    button(x,y,w,34.,t,primary)
}
pub(super) fn disabled(x:f32,y:f32,w:f32,t:impl Into<SharedString>) -> Div {
    let fill=if w==500. {tone(0xd6dfe8,0x303b48)} else {tone(0xe4e9ef,0x333e4c)};
    at(x,y,w,34.).rounded(px(skin::button_radius())).bg(fill)
        .flex().items_center().justify_center().overflow_hidden().px(px(4.))
        .child(label(t,13.,SUB).text_color(tone(0x606f7f,0xa4b0c0)).min_w_0().truncate())
}
pub(super) fn segment(x:f32,y:f32,w:f32,t:impl Into<SharedString>,on:bool)->Div {
    let text:SharedString=t.into();
    at(x,y,w,30.).rounded(px(7.5)).flex().items_center().justify_center()
        .text_color(if on {rgb(TEAL)}else{tone(0x40556b,0xb7c2cf)})
        .when(!on,|d|d.hover(|s|s.text_color(rgb(INK))))
        .child(div().min_w_0().truncate().text_size(px(13.)).line_height(px(18.)).child(text))
}
pub(super) fn caption_text(page:Page,control:bool)->&'static str {
    if control { return tr("轻传设置","QingDrop settings"); }
    match page {
        History=>tr("传输记录","Transfer history"),
        Send=>tr("发送文件","Send files"),
        _=>tr("轻传","QingDrop"),
    }
}
fn foot(x:f32,y:f32,w:f32,text:impl Into<SharedString>,on:bool)->Div{
    let title:SharedString=text.into();
    at(x,y,w,30.).rounded(px(7.5)).flex().items_center().justify_center()
        .text_color(rgb(if on{TEAL}else{SUB})).when(on,|s|s.bg(rgb(TINT)))
        .hover(|s|s.bg(rgb(TINT)).text_color(rgb(TEAL)))
        .child(div().min_w_0().truncate().text_size(px(13.)).line_height(px(18.)).child(title))
}
// The rail includes Home at index zero, while editor slots start with General.
pub(super) fn settings_slot(key: &str) -> Option<usize> {
    navigation::desk_items().iter().skip(1).position(|&(name, _)| name == key)
}

type SettingsTab = (usize, &'static str, String);
fn settings_tabs(
    state: &live::Snapshot,
    items: &[(&'static str, &'static str)],
    order: &[usize],
    show_mcp: bool,
) -> Vec<SettingsTab> {
    let mut tabs = Vec::new();
    let mut plugins = Vec::new();
    let mut updates = None;
    let mut after_network = None;
    let mut seen = std::collections::HashSet::new();
    let history = navigation::desk_history();
    // Use the author's rail order. Include registrations that precede an update
    // to the rail's explicit index list, and only render each live slot once.
    for i in order.iter().copied()
        .chain(1..items.len())
        .chain(state.apps.items().map(|(slot, _)| slot + 1))
    {
        let Some(slot) = i.checked_sub(1) else { continue };
        if slot == navigation::WIFI || Some(slot) == history || !seen.insert(slot) {
            continue;
        }
        if let Some(app) = state.apps.page(slot) {
            plugins.push((slot, app.glyph(), app.name.clone()));
            continue;
        }
        let Some(&(key, glyph)) = items.get(i) else { continue };
        if key == "set.tab.mcp" && !show_mcp { continue; }
        let entry = (slot, glyph, L::t(key));
        if key == "set.tab.updates" {
            updates = Some(entry);
        } else {
            tabs.push(entry);
            if key == "set.tab.network" { after_network = Some(tabs.len()); }
        }
    }
    tabs.insert(after_network.unwrap_or(tabs.len()), (
        navigation::WIFI, "\u{e701}", wireless::title(&state.wifi).to_owned(),
    ));
    if let Some(slot) = history {
        tabs.push((slot, "\u{e81c}", L::t("hist.heading")));
    }
    tabs.extend(plugins);
    tabs.extend(updates);
    tabs
}

fn pending(s:&live::Snapshot)->&str{
    s.devices.iter().map(|d| &d["ask"]).filter(|a|a["receiving"]!=true)
        .map(|a|nearby::field(a,"id")).find(|id|!id.is_empty()).unwrap_or("")
}

impl Ui {
    pub(super) fn desk_caption(&self,root:Div,width:f32,w:&Window,cx:&mut Context<Self>)->Div{
        let header=at(0.,0.,width,CAP).bg(tone(0xeff4f9,0x242b34))
            .child(at(0.,0.,width-92.,CAP).window_control_area(WindowControlArea::Drag))
            .child(logo(12.,8.,16.,w))
            .child(txt(35.,16.,width-130.,caption_text(self.page,self.desk.control),12.,INK))
            .child(press(at(width-92.,0.,46.,CAP).hover(|s|s.bg(rgb(TINT)))
                .child(icon(23.,16.,"\u{e921}",10.,INK)),112001,cx,|_,w,_|w.minimize_window()))
            .child(press(at(width-46.,0.,46.,CAP).group("desk-close")
                .hover(|s|s.bg(gpui::rgb(0xc42b1c)))
                .child(icon(23.,16.,"\u{e8bb}",10.,INK)
                    .group_hover("desk-close",|s|s.text_color(gpui::rgb(0xffffff)))),
                112002,cx,|s,w,cx|s.close_panel(w,cx)));
        root.child(header)
    }
    pub(super) fn desk_switch(&mut self,receive:bool,radar:bool,w:&mut Window,cx:&mut Context<Self>){
        w.blur();
        self.quick_popup=None;
        self.plugin_peer=None;
        self.thumb_drag=None;
        self.desk.rename=false;
        self.desk.receive=receive;
        self.desk.radar=radar;
        self.desk.transition=Some(Instant::now());
        self.glide=Default::default();
        self.scroll=ScrollHandle::new();
        self.peer_glide=Default::default();
        self.peers=ScrollHandle::new();
        cx.notify();
    }
    fn desk_keys(&mut self,e:&KeyDownEvent,w:&mut Window,cx:&mut Context<Self>){
        let key=e.keystroke.key.as_str();
        if self.desk.rename || self.plugin_peer.is_some() {return;}
        if self.links_ui.open() {self.radar_keys(e,w,cx);return;}
        if self.quick_popup.is_some(){
            if key=="escape"{self.quick_popup=None;cx.notify();cx.stop_propagation();}
            return
        }
        if key=="escape" && self.desk.radar && !self.state.devices.iter().any(|v|v["confirmCancel"]==true) {
            self.desk_switch(false,false,w,cx);
            cx.stop_propagation();
            return
        }
        if key=="v" && e.keystroke.modifiers.control && self.desk.receive {
            self.desk_switch(false,false,w,cx);
        }
        if key=="escape" || (key=="v" && e.keystroke.modifiers.control) {
            self.radar_keys(e,w,cx);
        } else if !self.desk.receive && !self.desk.radar {
            self.cast_send_keys(e,w,cx);
        }
    }
    fn desk_brand(&self,w:&mut Window,cx:&mut Context<Self>)->Div{
        let title=at(0.,CAP,WIDTH,76.)
            .child(logo(20.,20.,40.,w))
            .child(strong(txt(68.,40.,48.,"轻传",19.,INK)))
            .child(txt(114.,42.,112.,"QingDrop",11.,SUB));
        let position=motion::slide(w,cx,"desk-choice",if self.desk.receive{TAB}else{0.},self.still);
        let mut tabs=at(288.,21.,232.,38.).rounded(px(10.)).bg(tone(0xd2dce6,0x151b23))
            .child(at(4.+position,4.,TAB,30.).rounded(px(7.5)).bg(rgb(CARD)).border_1()
                .border_color(tone(0xc1ccda,0x47576a)));
        for (i,t) in [tr("发送文件","Send"),tr("接收文件","Receive")].into_iter().enumerate(){
            let recv=i==1;
            let active=self.desk.receive==recv;
            let tab=segment(4.+i as f32*TAB,4.,TAB,t,active);
            tabs=tabs.child(press(tab,112010+i,cx,move|s,w,cx|{
                if s.desk.receive != recv || s.desk.radar {s.desk_switch(recv,false,w,cx);}
            }));
        }
        title.child(tabs)
    }
    fn desk_footer(&self,y:f32,cx:&mut Context<Self>)->Div{
        let version = format!("v{}", nekodrop_core::APP_VERSION);
        let mut info = at(15.,5.,94.,30.).rounded(px(6.)).hover(|s|s.bg(rgb(TINT)))
            .child(numeric(txt(5.,15.,79.,version,11.,if self.banner{TEAL}else{SUB})));
        if self.banner {
            info=info.child(at(80.,12.,6.,6.).rounded_full().bg(rgb(TEAL)));
        }
        at(0.,y,WIDTH,FOOT)
            .child(at(20.,0.,500.,1.).bg(tone(0xbcc9d6,0x475362)))
            .child(press(info,112021,cx,
                |s,_,cx|s.open_tab(Settings,settings_slot("set.tab.updates"),cx)))
            .child(press(foot(232.,5.,96.,tr("传输记录","History"),false),112024,cx,|s,_,cx|s.open(History,cx)))
            .child(press(foot(330.,5.,96.,tr("快捷控制","Controls"),self.quick_popup.is_some()),
                112025,cx,|s,_,_|{if s.quick_popup.take().is_none(){s.quick_popup=Some(Instant::now());}}))
            .child(press(foot(428.,5.,96.,tr("设置","Settings"),false),112026,cx,|s,_,cx|s.open(Settings,cx)))
    }
    fn desk_radar(&mut self,win:&mut Window,cx:&mut Context<Self>)->(Div,f32) {
        let mut header=card(0.,440.).child(heading(16.,31.,175.,tr("附近设备","Nearby devices")));
        let registered = nekodrop_core::modules::Modules::VIEWS;
        let views: Vec<usize> = if self.demo || self.live.is_none() {
            (0..registered.len()).collect()
        } else {
            self.state.views.iter().copied().filter(|&v| v < registered.len()).collect()
        };
        let len = views.len();
        let width = (len as f32 * 78.).min(286.);
        let mut choices = div().relative().w(px(len as f32 * 78.)).h(px(36.)).flex_shrink_0();
        for (k, &i) in views.iter().enumerate() {
            let key = format!("view.{}", registered[i]);
            let mut label = L::t(&key);
            if label == key { label = registered[i].to_string(); }
            choices = choices.child(click(btn(k as f32 * 78., 0., 72., label, self.mode == i),
                400_000 + i, cx, move |s,_,_| {
                    s.mode = i;
                    s.dispatch(live::Action::Settings(json!({"DeviceView":registered[i]})));
                }));
        }
        if len != 0 {
            header = header.child(at(482.-width,14.,width,38.).id("device-views")
                .overflow_x_scroll().child(choices));
        }
        let map=self.stage(466.,358.,win,cx);
        let n=self.state.files.len();
        let text=if n==0 {tr("选择设备后添加文件","Choose a device to add files").to_owned()}
            else {L::f("main.count",&[&n])};
        let inner=header.child(line(16.,60.,466.)).child(at(16.,66.,466.,358.).overflow_hidden().child(map));
        (div().relative().w(px(WIDTH)).h(px(474.)).flex_shrink_0()
            .child(inner).child(txt(26.,458.,380.,text,12.,SUB))
            .child(press(foot(390.,444.,130.,tr("返回发送面板","Back to send"),true),
                112053,cx,|s,w,cx|s.desk_switch(false,false,w,cx))),474.)
    }
    fn desk_messages(&self,mut d:Div,h:f32,cx:&mut Context<Self>)->(Div,f32){
        let mut y=0.;
        if self.state.download.is_some() || self.banner {
            let mut row=at(20.,0.,500.,38.).rounded(px(8.)).bg(rgb(TINT));
            if self.state.download.is_some() {
                row=row.child(txt(12.,19.,475.,self.state.update_status.clone(),12.,INK));
            } else {
                let tag=self.state.update_tag.as_deref().unwrap_or("").trim_start_matches('v');
                let title=L::f(if self.state.update_preview{"update.barPreview"}else{"update.bar"},&[&tag]);
                row=row.child(strong(txt(12.,19.,266.,title,12.,INK)))
                    .child(click(button(280.,4.,102.,30.,L::t("update.now"),true),112061,cx,|s,_,_|{
                        if let Some(t)=s.state.update_tag.clone(){s.dispatch(live::Action::Update(Some(t)))}
                        else {s.banner=false;}
                    }))
                    .child(click(button(390.,4.,102.,30.,L::t("update.later"),false),112062,cx,|s,_,_|{
                        if let Some(t)=s.state.update_tag.clone(){s.dispatch(live::Action::Skip(t))}
                        s.banner=false;
                    }));
            }
            d=d.child(row);
            y=48.;
        }
        let (mut d,mut y)=self.plugin_bars(d,y,h,WIDTH,cx);
        if self.state.race["dir"].is_number(){
            let name=race::protocol_name(self.state.race["protocol"].as_str().unwrap_or(""));
            let busy=self.state.race["busy"].is_string();
            let mode=if busy{"正在校验"}else if self.state.race["dir"]==0{"发送 1 GB"}else{"等待接收 1 GB"};
            let mut row=card(y,48.).child(txt(16.,24.,240.,format!("竞速 · {name} · {mode}"),13.,INK))
                .child(click(btn(378.,6.,106.,tr("取消","Cancel"),false),112064,cx,
                    |s,_,_|s.dispatch(live::Action::Race(json!({"op":"cancel"})))));
            if self.state.race["protocol"]=="xiaomi" && self.state.race["dir"]==1 && !busy {
                row=row.child(click(btn(264.,6.,106.,tr("显示二维码","Show QR"),true),112065,cx,
                    |s,_,cx|xiaomi_share::open(s,cx)));
            }
            d=d.child(row);
            y+=58.;
        }
        (d,y)
    }
    pub(super) fn desk_home(&mut self,mut root:Div,width:f32,height:f32,w:&mut Window,cx:&mut Context<Self>)->Div{
        if self.race_nav.take()==Some(true) && let Some(slot)=self.state.apps.find(live::race::WORKER) {
            let me=cx.weak_entity();
            w.defer(cx,move|_,cx|{let _=me.update(cx,|s,cx|s.open_tab(Settings,Some(slot),cx));});
        }
        if !self.demo && self.page==Main && !self.desk.rename && !self.links_ui.open() {
            let id=pending(&self.state).to_string();
            if id!=self.desk.last_offer {
                if !id.is_empty(){self.desk_switch(true,false,w,cx);}
                self.desk.last_offer=id;
            }
        }
        let h=(height-TOP-FOOT-8.).max(1.);
        let x=((width-WIDTH)*0.5).max(0.).round();
        let (page,ph)=if self.desk.receive {self.cast_receive(w,cx)}
            else if self.desk.radar {self.desk_radar(w,cx)}
            else {self.cast_send(w,cx)};
        let (messages,y)=self.desk_messages(div().relative().w(px(WIDTH)).flex_shrink_0(),h,cx);
        let mut fade=1.;
        if !self.still && let Some(at)=self.desk.transition {
            let p=(at.elapsed().as_secs_f32()/0.16).min(1.);
            if p<1. {fade=placement::fluent(p,true);w.request_animation_frame();}
            else {self.desk.transition=None;}
        }
        let full=ph+y+3.;
        let body=messages.h(px(full)).child(at(0.,y+5.*(1.-fade),WIDTH,ph)
            .opacity(0.5+0.5*fade).child(page)).on_scroll_wheel(cx.listener(Self::wheel));
        let clip=at(0.,TOP,WIDTH,h).id("desk-scroll").track_scroll(&self.scroll)
            .overflow_y_scroll().child(body);
        let thumb=(h*h/full.max(h)).max(28.);
        let content=div().relative().w(px(WIDTH)).h(px(height)).flex_shrink_0()
            .child(self.desk_brand(w,cx))
            .child(clip)
            .child(self.scrollbar(532.,5.,TOP,h,thumb,cx))
            .child(self.desk_footer(height-FOOT,cx));
        root=root.on_key_down(cx.listener(Self::desk_keys))
            .child(at(x,0.,width.min(WIDTH),height).id("desk-surface").overflow_x_scroll()
                .drag_over::<ExternalPaths>(|s,_,_,_|s.border_2().border_color(rgb(TEAL)))
                .on_drop(cx.listener(|s,drop:&ExternalPaths,w,cx|{
                    let paths=Self::paths(drop);
                    if !paths.is_empty() && !s.links_ui.open(){
                        if s.desk.receive || s.desk.radar {s.desk_switch(false,false,w,cx);}
                        s.stage_files(paths);
                        cx.stop_propagation();
                    }
                })).child(content));
        self.quick_menu(root,height,w,cx)
    }
    // The settings host owns its editor. Saving or closing it never navigates
    // the other window or clears its staged files and device selection.
    pub(super) fn desk_settings(&mut self,root:Div,width:f32,height:f32,w:&mut Window,cx:&mut Context<Self>)->Div{
        let plugin_page = || settings_slot("set.tab.plugins").or_else(|| settings_slot("set.tab.general"));
        if self.nav.tab.is_some_and(|i|i>=apps::FIRST && self.state.apps.page(i).is_none()){
            self.navigate(plugin_page(),w,cx);
        }
        if let Some(show)=self.race_nav.take(){
            if show {
                if let Some(slot)=self.state.apps.find(live::race::WORKER){self.navigate(Some(slot),w,cx);}
            } else if self.nav.tab.and_then(|i|self.state.apps.page(i)).is_some_and(|p|p.owner==live::race::WORKER){
                self.navigate(plugin_page(),w,cx);
            }
        }
        let show_mcp=self.demo || mcp::installed();
        let order=navigation::desk_order(&self.state.apps,show_mcp);
        let tabs=settings_tabs(&self.state,navigation::desk_items(),&order,show_mcp);
        let mut list=div().relative().w(px(174.)).h(px(tabs.len() as f32*40.+8.)).flex_shrink_0();
        for (i,(slot,glyph,title)) in tabs.into_iter().enumerate(){
            let on=self.nav.tab==Some(slot);
            let c=if on{TEAL}else{INK};
            let row=at(12.,4.+i as f32*40.,150.,36.)
                .rounded(px(8.))
                .when(on,|d|d.bg(rgb(TINT)))
                .when(!on,|d|d.hover(|s|s.bg(rgb(BG))))
                .child(icon(19.,18.,glyph,15.,if on{c}else{SUB}))
                .child(txt(36.,18.,110.,title,13.,c).when(on,|d|d.font_weight(FontWeight::SEMIBOLD)));
            list=list.child(press(row,112200+i,cx,move|s,w,cx|s.navigate(Some(slot),w,cx)));
        }
        let (glyph,label,next)=match self.state.color_mode.as_str(){
            "dark"=>("\u{e708}",tr("深色","Dark"),"light"),
            "light"=>("\u{e706}",tr("浅色","Light"),"system"),
            _=>("\u{e7f4}",tr("跟随系统","System"),"dark")
        };
        let mode=at(12.,height-48.,150.,36.).rounded(px(8.)).hover(|s|s.bg(rgb(TINT)))
            .child(icon(19.,18.,glyph,14.,SUB)).child(txt(36.,18.,95.,label,13.,SUB))
            .child(icon(132.,18.,"\u{e895}",12.,SUB));
        let left=at(0.,CAP,176.,height-CAP).bg(rgb(CARD)).border_r_1().border_color(rgb(EDGE))
            .child(logo(16.,16.,32.,w)).child(heading(58.,33.,100.,tr("轻传设置","Settings")))
            .child(line(16.,64.,144.))
            .child(at(0.,70.,175.,(height-162.).max(1.)).id("desk-settings-tabs").overflow_y_scroll().child(list));
        let mut page=at(176.,0.,forms::WIDTH,height).overflow_hidden();
        if let Some(wifi)=self.nav.wireless.as_ref(){page=page.child(wifi.clone());}
        else if let Some(editor)=self.nav.editor.as_ref(){page=page.child(editor.clone());}
        let canvas=div().relative().w(px(176.+forms::WIDTH)).h(px(height)).flex_shrink_0()
            .child(left).child(page)
            .child(line(16.,height-56.,144.))
            .child(press(mode,112100,cx,move|s,_,cx|{
                s.state.color_mode=next.into();
                skin::activate(&s.state);
                if s.live.is_some(){s.dispatch(live::Action::Settings(json!({"ColorMode":next})));}
                cx.refresh_windows();
            }));
        root.child(at(0.,0.,width,height).id("desk-settings").overflow_x_scroll().child(canvas))
    }
}

#[cfg(test)]
mod tests{
    use super::*;
    #[::core::prelude::v1::test]
    fn windows_scales_share_exact_logo_frames() {
        for n in [16,20,24,28,32,36,40,48,50,60,64,70,80,100,120,160] {
            let (actual,png) = icon_frame(ICONS,n).unwrap();
            assert_eq!(actual,n);
            assert_eq!(u32::from_be_bytes(png[16..20].try_into().unwrap()),n);
            assert_eq!(u32::from_be_bytes(png[20..24].try_into().unwrap()),n);
        }
        assert!(icon_frame(&ICONS[..8],16).is_none());
    }
    #[::core::prelude::v1::test]
    fn settings_include_a_new_item_before_the_rail_order_changes() {
        let mut items = vec![("nav.home", ""), ("set.tab.general", "\u{e713}")];
        let order = [0, 1];
        items.push(("set.tab.future", "\u{e70b}"));
        let tabs = settings_tabs(&live::Snapshot::default(), &items, &order, false);
        assert!(tabs.iter().any(|t| t.0 == 1 && t.1 == "\u{e70b}"));
    }
    #[::core::prelude::v1::test]
    fn settings_follow_live_plugins_without_duplicate_rows() {
        let mut state = live::Snapshot::default();
        let doc = json!({"schema":"nekopage/1","route":"inbox","icon":"folder",
            "sections":[{"rows":[{"buttons":[{"id":"save","label":"Save"}]}]}]});
        state.apps.mount("plugin:sample", "Sample", &doc, false).unwrap();
        let app = state.apps.find("plugin:sample").unwrap();
        let mut order = navigation::desk_order(&state.apps, false);
        order.extend([0, app + 1, navigation::WIFI + 1]);
        let items = navigation::desk_items();
        let tabs = settings_tabs(&state, items, &order, false);
        let slots: Vec<_> = tabs.iter().map(|t| t.0).collect();
        assert_eq!(slots.iter().copied().collect::<std::collections::HashSet<_>>().len(), slots.len());
        assert!(tabs.iter().any(|t| t.0 == app && t.1 == "\u{e8b7}" && t.2 == "Sample"));
        let network = settings_slot("set.tab.network").unwrap();
        let mcp = settings_slot("set.tab.mcp").unwrap();
        assert_eq!(slots[slots.iter().position(|&s| s == network).unwrap() + 1], navigation::WIFI);
        assert_eq!(slots.last().copied(), settings_slot("set.tab.updates"));
        assert!(!slots.contains(&mcp));
        if let Some(history) = navigation::desk_history() { assert!(slots.contains(&history)); }
        state.apps.remove("plugin:sample");
        let current = settings_tabs(&state, items, &order, true);
        assert!(current.iter().any(|t| t.0 == mcp));
        assert!(current.iter().all(|t| t.0 != app));
    }
    #[::core::prelude::v1::test]
    fn request_transition_only_for_unanswered_offers(){
        let mut s=live::Snapshot::default();
        assert_eq!(pending(&s),"");
        s.devices=vec![json!({"ask":{"id":"first","receiving":true}}),json!({"ask":{"id":"next"}})];
        assert_eq!(pending(&s),"next");
        s.devices.pop();
        assert_eq!(pending(&s),"");
    }
    #[::core::prelude::v1::test]
    fn control_surface_has_space_for_the_primary_action(){
        assert!(642.-TOP-FOOT-8. >= 152.+12.+194.+12.+66.+12.+34.);
        assert_eq!(WIDTH-20.-288.,TAB*2.+8.);
        assert_eq!(176.+forms::WIDTH,728.);
    }
}
