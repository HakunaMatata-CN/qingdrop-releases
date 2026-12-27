// SPDX-License-Identifier: GPL-2.0-only
// QingDrop 2026-12-27. A separate Windows control surface for NekoDrop's existing
// snapshot + action interface. GPUI linking exception: docs/GPUI.md.
use super::*;
use serde_json::json;

// All panel metrics are device-independent. Window and content scroll separately.
const CAP: f32 = 32.;
pub(super) const TOP: f32 = 90.;
pub(super) const BODY_INSET:f32=TOP+14.;
const WIDTH:f32=736.;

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
    pub(super) radar: bool,
    last_offer: String,
    pub(super) transition: Option<Instant>,
}
pub(super) fn tr(zh: &'static str, en: &'static str) -> &'static str {
    if L::code().starts_with("zh") { zh } else { en }
}
pub(super) fn tone(light: u32, dark: u32) -> Rgba {
    gpui::rgb(if skin::style().dark { dark } else { light })
}
pub(super) fn card(y:f32,h:f32) -> Div {
    at(20.,y,696.,h).rounded(px(13.)).bg(rgb(CARD)).border_1().border_color(rgb(EDGE))
}
pub(super) fn heading(x:f32,cy:f32,w:f32,t:impl Into<SharedString>) -> Div {
    strong(txt(x,cy,w,t,16.,INK))
}
pub(super) fn line(x:f32,y:f32,w:f32) -> Div {
    at(x,y,w,1.).bg(tone(0xe1e9f3,0x354457))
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
pub(super) fn caption_text(_page:Page,_control:bool)->&'static str {tr("轻传","QingDrop")}
// Preserve the original layout box. Only the ink is rasterized on the
// monitor pixel grid; this also handles a move to a different DPI display.
#[derive(IntoElement)]
struct Sprite { index:u32, side:f32, color:u32, x:f32, y:f32 }
fn target_px(side:f32, scale:f32)->u32{
    (side*scale).round().clamp(1.,256.) as u32
}
fn render_symbol(index:u32, pixels:u32, c:u32)->std::sync::Arc<Image>{
    use std::{cell::RefCell,collections::BTreeMap,sync::Arc};
    thread_local! {
        static MASK: ::image::GrayImage = {
            let img=::image::load_from_memory(include_bytes!("glyphs.png")).expect("Feiye artwork").to_rgba8();
            ::image::GrayImage::from_fn(img.width(),img.height(),|x,y|::image::Luma([img.get_pixel(x,y)[3]]))
        };
        static CACHE: RefCell<BTreeMap<(u32,u32,u32),Arc<Image>>> = Default::default();
    }
    CACHE.with_borrow_mut(|cache|{
        if cache.len()>512 {cache.clear();}
        cache.entry((index,pixels,c)).or_insert_with(||{
            let mask=MASK.with(|strip|{
                let g=::image::imageops::crop_imm(strip,(index%10)*144,(index/10)*144,144,144).to_image();
                ::image::imageops::resize(&g,pixels,pixels,::image::imageops::FilterType::Lanczos3)
            });
            let tile=::image::RgbaImage::from_fn(pixels,pixels,|x,y|{
                let a=mask.get_pixel(x,y)[0];
                ::image::Rgba([(c>>16) as u8,(c>>8) as u8,c as u8,if a<4{0}else{a}])
            });
            let mut out=std::io::Cursor::new(Vec::new());
            tile.write_to(&mut out,::image::ImageFormat::Png).expect("Feiye glyph");
            Arc::new(Image::from_bytes(ImageFormat::Png,out.into_inner()))
        }).clone()
    })
}
impl RenderOnce for Sprite{
    fn render(self,w:&mut Window,_:&mut App)->impl IntoElement{
        let scale=w.scale_factor().max(1.);
        let pixels=target_px(self.side,scale);
        let snap=|n:f32| (n*scale).round()/scale-n;
        let size=pixels as f32/scale;
        at(snap(self.x),snap(self.y),size,size).child(img(render_symbol(self.index,pixels,self.color)).size_full())
    }
}
pub(super) fn mapped_glyph(c:&str)->Option<&'static str>{
    Some(match c{
        "\u{e70d}"=>"chev_down", "\u{e70e}"=>"chev_up", "\u{e73e}"=>"check",
        "\u{ecca}"=>"radio_off", "\u{eccb}"=>"radio_on", "\u{e946}"=>"about",
        "\u{e8bb}"|"\u{e711}"=>"close", "\u{e74d}"=>"trash",
        "\u{e7ba}"=>"warning", "\u{e9d9}"=>"report", "\u{e8f1}"=>"code",
        "\u{e8bd}"=>"chat", "\u{e724}"=>"send", "\u{e8a5}"=>"license", "\u{e81e}"=>"heart",
        "\u{e7f4}"=>"pc", "\u{e7f8}"=>"laptop", "\u{e70a}"=>"tablet", "\u{e8ea}"=>"phone",
        "\u{e896}"=>"recv", "\u{e71b}"=>"link", "\u{e72e}"=>"lock",
        "\u{e735}"=>"pin", "\u{e734}"=>"unpin", "\u{e774}"=>"network", "\u{e77b}"=>"user",
        "\u{e701}"=>"wifi", "\u{e874}"=>"wifi3", "\u{e873}"=>"wifi2", "\u{e872}"=>"wifi1",
        "\u{e7c1}"=>"speed", "\u{e8b7}"=>"folder", "\u{e70b}"=>"note", "\u{e9d2}"=>"chart",
        "\u{e753}"=>"cloud", "\u{e90f}"=>"tools", "\u{e74c}"=>"plugin", "\u{e713}"=>"prefs",
        "\u{e719}"=>"store", "\u{e945}"=>"code", "\u{e8ab}"=>"relay", "\u{e81c}"=>"history",
        "\u{e700}"=>"menu", "\u{e706}"=>"sun", "\u{e708}"=>"moon", "\u{e710}"=>"add",
        "\u{e7c3}"=>"file", "\u{e8a7}"=>"open", "\u{e8c8}"=>"copy", "\u{e93c}"=>"send",
        "\u{e80f}"=>"home", "\u{eb44}"=>"radar", "\u{e8fd}"=>"list", "\u{f0e2}"=>"grid",
        _=>return None
    })
}
#[cfg(test)]
#[::core::prelude::v1::test]
fn native_settings_icons_match_monitor_pixels(){
    let src=::image::load_from_memory(include_bytes!("glyphs.png")).unwrap().to_rgba8();
    assert_eq!(src.dimensions(),(1440,1152));
    for i in 0..77 {
        let tile=::image::imageops::crop_imm(&src,(i%10)*144,(i/10)*144,144,144).to_image();
        assert!(tile.pixels().any(|p|p[3]>240),"empty icon {i}");
        assert!(tile.pixels().any(|p|p[3]>10 && p[3]<245),"aliased icon {i}");
        for j in 0..144{
            for (x,y) in [(0,j),(j,0),(143,j),(j,143)]{
                assert_eq!(tile.get_pixel(x,y)[3],0,"clipped icon {i}");
            }
        }
    }
    for (i, (key, _)) in parts::ICONS.iter().enumerate(){
        let name=mapped_glyph(parts::glyph_text(i)).unwrap_or_else(||panic!("unmapped icon {key}"));
        assert!(symbol_index(name).is_some(),"missing artwork for {key}");
    }
    for (scale,side) in [(1.,20),(1.25,25),(1.5,30),(1.75,35),(2.,40),(2.5,50)] {
        assert_eq!(target_px(20.,scale),side);
        for i in 0..77{let _ = render_symbol(i,side,0x185d9a);}
    }
}

fn symbol_index(name:&str)->Option<u32>{
    Some(match name {
        "send" => 0,
        "recv" => 1,
        "near" => 2,
        "history" => 3,
        "prefs" => 4,
        "wifi" => 5,
        "user" => 6,
        "relay" => 7,
        "plugin" => 8,
        "sliders" => 9,
        "about" => 10,
        "refresh" => 11,
        "file" => 12,
        "folder" => 13,
        "paste" => 14,
        "photo" => 15,
        "add" => 16,
        "close" => 17,
        "min" => 18,
        "max" => 19,
        "restore" => 20,
        "menu" => 21,
        "edit" => 22,
        "check" => 23,
        "right" => 24,
        "open" => 25,
        "moon" => 26,
        "sun" => 27,
        "laptop" => 28,
        "pc" => 29,
        "link" => 30,
        "layer" => 31,
        "copy" => 32,
        "up" => 33,
        "down" => 34,
        "shield" => 35,
        "clock" => 36,
        "floating" => 37,
        "bell" => 38,
        "image" => 39,
        "wifi3" => 40,
        "wifi2" => 41,
        "wifi1" => 42,
        "network" => 43,
        "store" => 44,
        "language" => 45,
        "keyboard" => 46,
        "power" => 47,
        "radius" => 48,
        "sort" => 49,
        "type" => 50,
        "tray" => 51,
        "chev_down" => 52,
        "chev_up" => 53,
        "trash" => 54,
        "radio_off" => 55,
        "radio_on" => 56,
        "warning" => 57,
        "report" => 58,
        "code" => 59,
        "chat" => 60,
        "heart" => 61,
        "license" => 62,
        "lock" => 63,
        "phone" => 64,
        "tablet" => 65,
        "pin" => 66,
        "unpin" => 67,
        "speed" => 68,
        "chart" => 69,
        "cloud" => 70,
        "tools" => 71,
        "note" => 72,
        "home" => 73,
        "radar" => 74,
        "list" => 75,
        "grid" => 76,

        _=>return None
    })
}
pub(super) fn glyph(name:&str,x:f32,y:f32,size:f32,color:u32)->Div{
    let index=symbol_index(name).unwrap_or(10);
    at(x,y,size,size).child(Sprite{index,side:size,color:skin::raw(color),x,y})
}

#[derive(Clone,Copy,PartialEq)]
enum View { SendFiles, ReceiveFiles, Nearby, Tab(usize) }
impl View {
    fn icon(self)->&'static str{
        match self {
            Self::SendFiles=>"send",Self::ReceiveFiles=>"recv",Self::Nearby=>"near",
            Self::Tab(navigation::HISTORY)=>"history",Self::Tab(navigation::WIFI)=>"wifi",
            Self::Tab(i)=>match navigation::desk_items().get(i+1).map(|row|row.0) {
                Some("set.tab.general")=>"prefs",Some("set.tab.network")=>"network",
                Some("set.tab.appleid")=>"user",Some("set.tab.mta")=>"relay",
                Some("set.tab.plugins")=>"plugin",Some("set.tab.store")=>"store",
                Some("set.tab.hardware")=>"sliders",Some("set.tab.mcp")=>"code",
                Some("set.tab.updates")=>"about",_=>"plugin"
            }
        }
    }
    fn label(self,fallback:&str)->String {
        match self {
            Self::SendFiles=>tr("发送文件","Send files"),
            Self::ReceiveFiles=>tr("接收文件","Receive files"),
            Self::Nearby=>tr("附近设备","Nearby devices"),
            Self::Tab(navigation::HISTORY)=>tr("传输记录","History"),
            Self::Tab(i) if Some(i)==settings_slot("set.tab.updates")=>tr("关于与更新","About & updates"),
            Self::Tab(i) if Some(i)==settings_slot("set.tab.appleid")=>tr("Apple 账号","Apple account"),
            Self::Tab(i) if Some(i)==settings_slot("set.tab.general")=>tr("常规","General"),
            _=>fallback
        }.to_owned()
    }
}

fn maximized(w:&Window)->bool{
    unsafe{windows_sys::Win32::UI::WindowsAndMessaging::IsZoomed(placement::handle(w) as _)!=0}
}
fn zoom(w:&Window){
    use windows_sys::Win32::UI::WindowsAndMessaging::{PostMessageW,WM_SYSCOMMAND,SC_RESTORE,SC_MAXIMIZE};
    let op=if maximized(w){SC_RESTORE}else{SC_MAXIMIZE};
    unsafe{PostMessageW(placement::handle(w) as _,WM_SYSCOMMAND,op as usize,0);}
}
fn rail_fill()->Rgba{tone(0xedf3fa,0x1a222e)}
fn rail_step(height:f32, count:usize)->f32{
    ((height-236.)/count.max(1) as f32).clamp(34.,46.).floor()
}
fn transfer_meter(state:&live::Snapshot)->Option<f32>{
    state.devices.iter().find_map(|v|{
        let a=&v["ask"];
        let p=if a["receiving"]==true && a["receiveProgressKnown"]!=false {&a["progress"]}
              else if v["canCancel"]==true && a.is_null(){&v["progress"]}else{return None};
        p.as_f64().map(|v| (v as f32).clamp(0.,1.))
    })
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
        let h=at(0.,0.,width,CAP)
            .child(at(0.,0.,(width-138.).max(1.),CAP).window_control_area(WindowControlArea::Drag))
            .child(press(at(width-138.,0.,46.,CAP).hover(|s|s.bg(rgb(TINT)))
                .child(glyph("min",15.,8.,16.,SUB)),112001,cx,|_,w,_|w.minimize_window()))
            .child(press(at(width-92.,0.,46.,CAP).hover(|s|s.bg(rgb(TINT)))
                .child(glyph(if maximized(w){"restore"}else{"max"},15.,8.,16.,SUB)),
                112003,cx,|_,w,_|zoom(w)))
            .child(press(at(width-46.,0.,46.,CAP).group("desk-close")
                .hover(|s|s.bg(gpui::rgb(0xc42b1c)))
                .child(glyph("close",15.,8.,16.,SUB).group_hover("desk-close",|s|s.opacity(0.)))
                .child(at(15.,8.,16.,16.).opacity(0.).group_hover("desk-close",|s|s.opacity(1.))
                    .child(Sprite{index:17,side:16.,color:0xffffff,x:15.,y:8.})),
                112002,cx,|s,w,cx|s.close_panel(w,cx)));
        root.child(h)
    }
    pub(super) fn desk_goto(&mut self,tab:Option<usize>,w:&mut Window,cx:&mut Context<Self>){
        self.navigate(tab,w,cx)
    }
    fn current_view(&self)->View{
        if let Some(t)=self.nav.tab{View::Tab(t)}
        else if self.desk.receive{View::ReceiveFiles}
        else if self.desk.radar{View::Nearby}
        else{View::SendFiles}
    }
    fn pick_view(&mut self,view:View,w:&mut Window,cx:&mut Context<Self>){
        if view==self.current_view(){return}
        match view{
            View::Tab(slot)=>self.navigate(Some(slot),w,cx),
            _=>self.desk_switch(view==View::ReceiveFiles,view==View::Nearby,w,cx),
        }
    }
    fn sidebar(&self,width:f32,h:f32,tabs:&[SettingsTab],w:&mut Window,cx:&mut Context<Self>)->Div{
        let tight=width<130.;
        let gap=if tight{7.}else{14.};
        let row=width-2.*gap;
        let here=self.current_view();
        let about=settings_slot("set.tab.updates").map(View::Tab);
        let mut entries=vec![(View::SendFiles,"",""),(View::ReceiveFiles,"",""),(View::Nearby,"",""),
            (View::Tab(navigation::HISTORY),"\u{e81c}","")];
        for (slot,ic,title) in tabs {
            let view=View::Tab(*slot);
            if Some(view)!=about && *slot!=navigation::HISTORY {entries.push((view,*ic,title.as_str()));}
        }
        let delta=rail_step(h,entries.len());
        let slot_h=delta-3.;
        let top=if tight{63.}else{80.};
        let offset=if tight{0.}else{27.};
        let group=if tight{16.}else{55.};
        let sy=|i:usize| offset + delta*i as f32+if i>=4{group}else{0.};
        let full=sy(entries.len())+4.;
        let target=entries.iter().position(|r|r.0==here).map(sy);
        let at_y=motion::slide(w,cx,"qd-nav-y",target.unwrap_or(full),self.still);
        let a=motion::glide_to(w,cx,"qd-nav-fill",if target.is_some(){1.}else{0.},self.still,0.12);
        let mut list=div().relative().w(px(width-1.)).h(px(full)).flex_shrink_0()
            .child(line(gap+4.,offset+delta*4.+7.,row-8.))
            .child(at(gap,at_y,row,slot_h).rounded(px(9.)).bg(rgb(TINT)).opacity(a)
                .child(at(0.,(slot_h-18.)/2.,3.,18.).rounded(px(2.)).bg(rgb(TEAL))));
        if !tight{
            list=list.child(txt(28.,11.,row-14.,tr("文件传输","Transfers"),12.,SUB))
                .child(txt(28.,sy(4)-17.,row-14.,tr("应用设置","Preferences"),12.,SUB));
        }
        for (i,(view,upstream,text)) in entries.iter().copied().enumerate(){
            let active=here==view;
            let ink=if active{TEAL}else{INK};
            let line_color=if active{TEAL}else{SUB};
            let title=view.label(text);
            let mut item=at(gap,sy(i),row,slot_h).rounded(px(9.))
                .when(!active,|d|d.hover(|s|s.bg(tone(0xe2ecf7,0x233548))));
            let gx=if tight{(row-20.)/2.}else{13.};
            let art=match view{
                View::Tab(j) if j>=apps::FIRST && j!=navigation::HISTORY && j!=navigation::WIFI && !upstream.is_empty()=>
                    icon(gx+9.5,slot_h/2.,upstream,16.,line_color),
                _=>parts::icon_art(upstream,gx+10.,slot_h/2.,16.,line_color)
                    .unwrap_or_else(||glyph(view.icon(),gx,(slot_h-20.)/2.,20.,line_color))
            };
            item=item.child(art);
            let pct=if i==3{transfer_meter(&self.state)}else{None};
            if !tight {
                item=item.child(txt(44.,slot_h/2.,row-if pct.is_some(){88.}else{48.},title.clone(),14.,ink)
                    .when(active,strong));
            }
            if let Some(p)=pct{
                item=item.child(at(12.,slot_h-4.,(row-24.)*p,2.).rounded(px(1.)).bg(rgb(TEAL)));
                if !tight{item=item.child(numeric(txt(row-46.,slot_h/2.,40.,format!("{:.0}%",100.*p),11.,TEAL)).justify_end());}
            }
            if i==1 && !pending(&self.state).is_empty(){item=item.child(radar::disc(row-12.,slot_h/2.,4.,TEAL));}
            let slot=match view{View::Tab(j) if j!=navigation::HISTORY=>Some(j+1), _=>None};
            let ignore=slot.is_some_and(|n|self.desk_held(n));
            let control=press(item,112200+i,cx,move|s,w,cx|{
                if !ignore{s.pick_view(view,w,cx);}
            }).active(|s|s.bg(rgb(TINT)));
            let control=if let Some(n)=slot{self.desk_reorder(control,n,cx)}else{control};
            list=list.child(if tight{control.tooltip(move|_,cx|cx.new(|_|plugin_views::BarTip(title.clone())).into())}else{control});
        }
        let foot=if tight{139.}else{73.};
        let brand=at(gap,if tight{14.}else{18.},row,46.)
            .child(logo(if tight{(row-40.)/2.}else{10.},3.,40.,w))
            .when(!tight,|d|d.child(label(tr("轻传","QingDrop"),20.,INK).font_weight(FontWeight::SEMIBOLD)
                .absolute().left(px(63.)).top(px(10.))));
        let mut pane=at(0.,0.,width,h).bg(rail_fill()).border_r_1().border_color(rgb(EDGE))
            .child(press(brand,112007,cx,|s,w,cx|s.pick_view(View::SendFiles,w,cx)))
            .child(at(0.,top,width-1.,(h-top-foot).max(1.)).id("qing-pages").overflow_y_scroll().child(list))
            .child(line(gap,h-foot+2.,row));
        let ay=h-foot+14.;
        if let Some(view)=about{
            let on=here==view;
            let c=if on{TEAL}else{INK};
            let mut item=at(gap,ay,if tight{row}else{row-42.},38.).rounded(px(9.))
                .when(on,|d|d.bg(rgb(TINT)).child(at(0.,10.,3.,18.).rounded(px(2.)).bg(rgb(TEAL))))
                .when(!on,|d|d.hover(|s|s.bg(tone(0xe2ecf7,0x233548))))
                .child(parts::icon_art("\u{e946}",if tight{row/2.}else{23.},19.,16.,if on{TEAL}else{SUB})
                    .unwrap_or_else(||glyph("about",if tight{(row-20.)/2.}else{13.},9.,20.,if on{TEAL}else{SUB})));
            if !tight{item=item.child(txt(44.,19.,row-86.,view.label(""),14.,c).when(on,strong));}
            if self.banner{item=item.child(radar::disc(if tight{row-6.}else{row-52.},10.,3.,TEAL));}
            pane=pane.child(press(item,112101,cx,move|s,w,cx|s.pick_view(view,w,cx)));
        }
        let dark=skin::style().dark;
        let next=if dark{"light"}else{"dark"};
        let bx=if tight{(width-34.)/2.}else{width-51.};
        let by=if tight{ay+80.}else{ay+2.};
        let theme=at(bx,by,34.,34.).rounded(px(8.)).hover(|s|s.bg(rgb(TINT)))
            .child(glyph(if dark{"sun"}else{"moon"},8.,8.,18.,SUB));
        let quick=at(if tight{bx}else{width-53.},if tight{ay+40.}else{26.},34.,34.)
            .rounded(px(9.)).hover(|s|s.bg(rgb(TINT))).child(glyph("sliders",8.,8.,18.,SUB));
        pane.child(press(theme,112100,cx,move|s,_,cx|{
            s.state.color_mode=next.into();
            skin::activate(&s.state);
            if s.live.is_some(){s.dispatch(live::Action::Settings(json!({"ColorMode":next})));}
            cx.refresh_windows();
        }).tooltip(move |_,cx|cx.new(|_|plugin_views::BarTip(if dark{tr("切换到浅色","Light mode")}else{tr("切换到深色","Dark mode")}.to_owned())).into()))
        .child(press(quick,112025,cx,|s,_,_|{if s.quick_popup.take().is_none(){s.quick_popup=Some(Instant::now());}})
           .tooltip(|_,cx|cx.new(|_|plugin_views::BarTip(tr("快捷控制","Quick controls").to_owned())).into()))
    }

    pub(super) fn desk_switch(&mut self,receive:bool,radar:bool,w:&mut Window,cx:&mut Context<Self>){
        if self.nav.tab.is_some(){self.navigate(None,w,cx);}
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
        if self.desk.rename {return;}
        if self.plugin_peer.is_some(){
            if key=="escape"{self.plugin_peer=None;cx.notify();cx.stop_propagation();}
            return;
        }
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
        if key=="escape" && self.desk.receive && !self.state.devices.iter().any(|v|v["confirmCancel"]==true){
            self.desk_switch(false,false,w,cx);
            cx.stop_propagation();
            return;
        }
        if key=="escape" || (key=="v" && e.keystroke.modifiers.control) {
            self.radar_keys(e,w,cx);
        } else if !self.desk.receive && !self.desk.radar {
            self.cast_send_keys(e,w,cx);
        }
    }

    fn desk_radar(&mut self,win:&mut Window,cx:&mut Context<Self>)->(Div,f32) {
        let mut header=card(0.,532.).child(heading(21.,31.,225.,tr("设备视图","Device view")));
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
            header = header.child(at(678.-width,14.,width,38.).id("device-views")
                .overflow_x_scroll().child(choices));
        }
        let map=self.stage(662.,452.,win,cx);
        let n=self.state.files.len();
        let text=if n==0 {tr("选择设备后添加文件","Choose a device to add files").to_owned()}
            else {L::f("main.count",&[&n])};
        let inner=header.child(line(16.,60.,662.)).child(at(16.,66.,662.,452.).overflow_hidden().child(map));
        (div().relative().w(px(WIDTH)).h(px(580.)).flex_shrink_0()
            .child(inner).child(txt(26.,556.,462.,text,12.,SUB))
            .child(press(foot(584.,541.,130.,tr("返回发送面板","Back to send"),true),
                112053,cx,|s,w,cx|s.desk_switch(false,false,w,cx))),580.)
    }
    fn desk_messages(&self,mut d:Div,h:f32,cx:&mut Context<Self>)->(Div,f32){
        let mut y=0.;
        if self.state.download.is_some() || self.banner {
            let mut row=at(20.,0.,696.,38.).rounded(px(8.)).bg(rgb(TINT));
            if self.state.download.is_some() {
                row=row.child(txt(12.,19.,671.,self.state.update_status.clone(),12.,INK));
            } else {
                let tag=self.state.update_tag.as_deref().unwrap_or("").trim_start_matches('v');
                let title=L::f(if self.state.update_preview{"update.barPreview"}else{"update.bar"},&[&tag]);
                row=row.child(strong(txt(12.,19.,462.,title,12.,INK)))
                    .child(click(button(476.,4.,102.,30.,L::t("update.now"),true),112061,cx,|s,_,_|{
                        if let Some(t)=s.state.update_tag.clone(){s.dispatch(live::Action::Update(Some(t)))}
                        else {s.banner=false;}
                    }))
                    .child(click(button(586.,4.,102.,30.,L::t("update.later"),false),112062,cx,|s,_,_|{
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
                .child(click(btn(574.,6.,106.,tr("取消","Cancel"),false),112064,cx,
                    |s,_,_|s.dispatch(live::Action::Race(json!({"op":"cancel"})))));
            if self.state.race["protocol"]=="xiaomi" && self.state.race["dir"]==1 && !busy {
                row=row.child(click(btn(460.,6.,106.,tr("显示二维码","Show QR"),true),112065,cx,
                    |s,_,cx|xiaomi_share::open(s,cx)));
            }
            d=d.child(row);
            y+=58.;
        }
        (d,y)
    }
    pub(super) fn desk_home(&mut self,mut root:Div,width:f32,height:f32,w:&mut Window,cx:&mut Context<Self>)->Div{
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
        if !self.demo && self.nav.tab.is_none() && !self.desk.rename && !self.links_ui.open(){
            let id=pending(&self.state).to_string();
            if id!=self.desk.last_offer{
                if !id.is_empty() && !self.desk.receive {self.desk_switch(true,false,w,cx);}
                self.desk.last_offer=id;
            }
        }
        let show_mcp=self.demo || mcp::installed();
        // Keep transfer actions and About anchored. The settings group uses
        // the author's saved plugin order and long-press threshold.
        let (next,order)=self.desk_rail(root,w,cx,show_mcp);
        root=next;
        let mut tabs=settings_tabs(&self.state,navigation::desk_items(),&order,show_mcp);
        tabs.sort_by_key(|t|order.iter().position(|&n|n==t.0+1).unwrap_or(usize::MAX));
        let rail=if width>=942.{212.}else if width>=917.{181.}else{64.};
        let h=(height-BODY_INSET).max(1.);
        let area=(width-rail).max(1.);
        let x=rail+((area-WIDTH)*0.5).max(0.).floor();
        let view=self.current_view();
        let title=view.label(tabs.iter().find(|t|self.nav.tab==Some(t.0)).map(|t|t.2.as_str()).unwrap_or(""));
        let mut page=div().relative().w(px(WIDTH)).h(px(height)).flex_shrink_0()
            .child(at(20.,37.,if self.nav.tab.is_none(){355.}else{683.},37.)
                .flex().items_center().overflow_hidden()
                .child(label(title,24.,INK).font_weight(FontWeight::BOLD).truncate()));
        let mut fade=1.;
        if !self.still && let Some(t)=self.desk.transition {
            let p=(t.elapsed().as_secs_f32()/0.18).min(1.);
            if p<1. {fade=0.38+0.62*placement::fluent(p,true);w.request_animation_frame();}
            else {self.desk.transition=None;}
        }
        if self.nav.tab.is_some(){
            let mut content=at(0.,TOP,WIDTH,h).overflow_hidden().opacity(fade);
            if let Some(pane)=&self.nav.wireless{
                if self.nav.tab==Some(navigation::WIFI){
                    content=content.child(at((WIDTH-forms::WIDTH)*0.5,0.,forms::WIDTH,h).child(pane.clone()))
                }else{content=content.child(pane.clone())}
            }else if let Some(ed)=&self.nav.editor{
                content=content.child(ed.clone())
            }
            page=page.child(content);
        }else{
            let name=if self.name.is_empty(){nekodrop_core::persistence::qingdrop_default_name()}else{self.name.clone()};
            let online=self.demo||(!self.offline && self.state.online);
            let chip=at(384.,39.,340.,33.).rounded(px(8.))
                .hover(|s|s.bg(rgb(TINT))).flex().items_center().justify_end().gap(px(8.)).px(px(10.))
                .child(div().size(px(7.)).rounded_full().flex_shrink_0().bg(if online{tone(0x18a77c,0x48cda7)}else{rgb(SUB)}))
                .child(label(name,13.,SUB).min_w_0().truncate())
                .child(div().relative().size(px(15.)).flex_shrink_0().child(glyph("edit",0.,0.,15.,SUB)));
            page=page.child(press(chip,112042,cx,|s,w,cx|{
                if !s.desk.receive{s.desk_switch(true,false,w,cx)}
                s.receive_rename(w,cx);
            }));
            let (body,ph)=if self.desk.receive {self.cast_receive(w,cx)}
                else if self.desk.radar {self.desk_radar(w,cx)}
                else {self.cast_send(w,cx)};
            let (messages,y)=self.desk_messages(div().relative().w(px(WIDTH)).flex_shrink_0(),h,cx);
            let full=ph+y;
            let contents=messages.h(px(full)).child(at(0.,y,WIDTH,ph).opacity(fade).child(body))
                .on_scroll_wheel(cx.listener(Self::wheel));
            let clip=at(0.,TOP,WIDTH,h).id("desk-scroll").track_scroll(&self.scroll)
                .overflow_y_scroll().child(contents);
            let thumb=(h*h/full.max(h)).max(28.);
            page=page.child(clip).child(self.scrollbar(727.,5.,TOP,h,thumb,cx));
            root=root.on_key_down(cx.listener(Self::desk_keys));
        }
        let surface=at(x,0.,area.min(WIDTH),height).id("desk-surface").overflow_x_scroll().child(page);
        let surface=if self.nav.tab.is_some(){surface}else{surface
            .drag_over::<ExternalPaths>(|s,_,_,_|s.bg(rgb(TINT)))
            .on_drop(cx.listener(|s,drop:&ExternalPaths,w,cx|{
                let paths=Self::paths(drop);
                if !paths.is_empty() && !s.links_ui.open() && s.plugin_peer.is_none(){
                    if s.desk.receive || s.desk.radar{s.desk_switch(false,false,w,cx);}
                    s.stage_files(paths);
                    cx.stop_propagation();
                }
            }))};
        root=root.child(self.sidebar(rail,height,&tabs,w,cx)).child(surface);
        self.quick_menu(root,height,w,cx)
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
        assert!(716.-BODY_INSET >= 583.);
        assert_eq!(WIDTH-40.,696.);
        assert_eq!(WIDTH,forms::WIDE);
        assert!(rail_step(716.,12) >= 38.);
    }
}
