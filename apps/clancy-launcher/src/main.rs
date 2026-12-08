//! The Clancy launcher (`Clancy Launcher.exe`): what `launcher.ps1` did, as a native window with
//! no script behind it.
//!
//! Arguments: `--lang en|pt` (the launcher's language, over `launcher.ini`); `--page 0..5` (the
//! page it opens on); `--dry-run` (no
//! window: prints what PLAY would write and start, to the console it was started from).
#![windows_subsystem = "windows"]

mod deps;
mod paths;
mod play;
mod services;
mod settings;
mod system;
mod texts;
mod ui;
mod update;

fn main() -> eframe::Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let lang = args.iter().position(|a| a == "--lang").and_then(|i| args.get(i + 1)).cloned();
    let page = args.iter().position(|a| a == "--page").and_then(|i| args.get(i + 1)).and_then(|p| p.parse::<usize>().ok());
    let root = paths::Root::find();
    if args.iter().any(|a| a == "--dry-run") {
        std::process::exit(dry_run(&root));
    }
    let options = eframe::NativeOptions {
        viewport: eframe::egui::ViewportBuilder::default()
            .with_inner_size([940.0, 720.0])
            .with_min_inner_size([760.0, 480.0])
            .with_title("Clancy")
            .with_icon(std::sync::Arc::new(ui::window_icon())),
        centered: true,
        ..Default::default()
    };
    eframe::run_native(
        "Clancy",
        options,
        Box::new(move |cc| {
            ui::fonts(&cc.egui_ctx);
            ui::style(&cc.egui_ctx);
            Ok(Box::new(ui::App::new(root, lang, page)))
        }),
    )
}

/// `--dry-run`: the files and the environment PLAY would write and the command it would start,
/// printed to the console this was started from; 1 when there is no layer or no game folder.
fn dry_run(root: &paths::Root) -> i32 {
    use windows_sys::Win32::System::Console::{ATTACH_PARENT_PROCESS, AttachConsole};
    // SAFETY: the parent's console, if it has one.
    unsafe { AttachConsole(ATTACH_PARENT_PROCESS) };
    let s = settings::Settings::load(&root.ini());
    let Some(layer) = &root.layer else {
        println!("clancy.exe not found (bin\\clancy.exe, or clancy.exe beside the launcher)");
        return 1;
    };
    if paths::game_exe(s.get("game_dir")) != paths::GameExe::Ok {
        println!("game folder not set or wrong in {}", root.ini().display());
        return 1;
    }
    if let Some(id) = paths::title_id(s.get("game_dir")) {
        let (file, menu) = play::menu_choices(&s, Some(layer));
        let data = layer.home.join("data").join(&id);
        for (name, values) in [("settings.ini", &file), ("menu_style.ini", &menu)] {
            for (k, v) in values {
                println!("{}: {k} = {v}", data.join(name).display());
            }
        }
    }
    let id = paths::title_id(s.get("game_dir"));
    for (k, v) in play::environment(&s, layer, id.is_some(), &paths::stamp_now()) {
        println!("{k}={v}");
    }
    println!("{} {}", layer.exe.display(), play::arguments(&s).join(" "));
    println!("log: {}", layer.home.join("logs").join("play.log").display());
    0
}
