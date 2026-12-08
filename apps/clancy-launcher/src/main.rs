//! The Clancy launcher (`Clancy Launcher.exe`): what `launcher.ps1` did, as a native window.
#![windows_subsystem = "windows"]

mod deps;
mod paths;
mod play;
mod services;
mod settings;
mod system;
mod texts;
mod update;

fn main() -> eframe::Result<()> {
    let options = eframe::NativeOptions {
        viewport: eframe::egui::ViewportBuilder::default().with_inner_size([940.0, 720.0]).with_title("Clancy"),
        ..Default::default()
    };
    eframe::run_native("Clancy", options, Box::new(|_cc| Ok(Box::new(App))))
}

struct App;

impl eframe::App for App {
    fn ui(&mut self, ui: &mut eframe::egui::Ui, _frame: &mut eframe::Frame) {
        eframe::egui::CentralPanel::default().show(ui, |ui| {
            ui.heading(texts::text(texts::Lang::En, "tab_game"));
        });
    }
}
