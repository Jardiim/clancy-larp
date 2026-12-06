//! Measuring aid, in every build (nothing without the variable):
//! `CLANCY_METRICS=<csv>` gets one line per present, for comparing runs and the phases of `CLANCY_AB` offline:
//!
//! - `frame`, `time_ms` (since the first line), `frame_ms` (since the last);
//! - `draws`: draws run on the host since the last present (the world is
//!   on screen from the first frame of 500 or more);
//! - `ram_commit_mb`, `ram_working_set_mb`: the process's private committed
//!   memory and working set;
//! - `vram_used_mb`, `vram_budget_mb`, `shared_used_mb`: the card's own
//!   memory this process uses and the budget the system gives it, and the
//!   PC's memory shared with the card in use (where what does not fit on
//!   the card goes), read every [`VRAM_EVERY`] presents;
//! - `ab`: the `CLANCY_AB` switches on (a bit each).

use std::io::Write;
use std::sync::{Mutex, OnceLock};

/// Presents between two readings of the card's memory (a system call each).
const VRAM_EVERY: u64 = 15;

struct Out {
    file: std::io::BufWriter<std::fs::File>,
    start: std::time::Instant,
    last_ms: f64,
    drawn: u64,
    vram: [u64; 3],
    lines: u64,
}

fn out() -> Option<&'static Mutex<Out>> {
    static OUT: OnceLock<Option<Mutex<Out>>> = OnceLock::new();
    OUT.get_or_init(|| {
        let path = std::env::var_os("CLANCY_METRICS")?;
        let mut file = std::io::BufWriter::new(std::fs::File::create(&path).ok()?);
        writeln!(
            file,
            "frame,time_ms,frame_ms,draws,ram_commit_mb,ram_working_set_mb,vram_used_mb,vram_budget_mb,shared_used_mb,ab"
        )
        .ok()?;
        tracing::info!(path = %std::path::Path::new(&path).display(), "metrics: a line per present");
        Some(Mutex::new(Out {
            file,
            start: std::time::Instant::now(),
            last_ms: 0.0,
            drawn: crate::draw::drawn(),
            vram: [0; 3],
            lines: 0,
        }))
    })
    .as_ref()
}

/// The title's present `frame` was counted.
pub(crate) fn presented(frame: u64) {
    use windows_sys::Win32::System::ProcessStatus::{K32GetProcessMemoryInfo, PROCESS_MEMORY_COUNTERS};
    use windows_sys::Win32::System::Threading::GetCurrentProcess;
    let Some(out) = out() else {
        return;
    };
    let mut c = PROCESS_MEMORY_COUNTERS { cb: size_of::<PROCESS_MEMORY_COUNTERS>() as u32, ..Default::default() };
    // SAFETY: a valid out structure of the size given.
    unsafe { K32GetProcessMemoryInfo(GetCurrentProcess(), &mut c, c.cb) };
    let drawn = crate::draw::drawn();
    let mut o = out.lock().unwrap_or_else(|e| e.into_inner());
    if o.lines.is_multiple_of(VRAM_EVERY)
        && let Some([budget, used, _, shared]) = crate::host::host().and_then(|h| h.video_memory())
    {
        o.vram = [used, budget, shared];
    }
    o.lines += 1;
    let now = o.start.elapsed().as_secs_f64() * 1000.0;
    let dt = now - o.last_ms;
    o.last_ms = now;
    let draws = drawn.saturating_sub(o.drawn);
    o.drawn = drawn;
    let mb = |b: u64| b >> 20;
    let [used, budget, shared] = o.vram.map(mb);
    let ab = crate::ab::bits();
    let _ = writeln!(
        o.file,
        "{frame},{now:.3},{dt:.3},{draws},{},{},{used},{budget},{shared},{ab}",
        mb(c.PagefileUsage as u64),
        mb(c.WorkingSetSize as u64),
    );
    // Whole lines on disk now and then: a run is often ended by force.
    if o.lines.is_multiple_of(60) {
        let _ = o.file.flush();
    }
}
