//! The residency priority of the title's targets: its render targets,
//! depth targets and the textures its passes write
//! (`CLANCY_TARGET_RESIDENCY`).
//!
//! The graphics kernel keeps a process's card memory under its budget by
//! moving allocations out of the card's memory, lowest priority first; at
//! the same priority it picks by its own rules. A target is read and
//! written by many passes of every frame, so one moved to the PC's memory
//! costs every frame over the bus. When the title makes its targets again
//! (an upscaler mode changed in the menu: its frame reset), the new ones
//! are made before the old are gone, the use goes past the budget for a
//! moment, and an allocation moved then may stay out: a run that went from
//! balanced to native went from 42 ms to 290 ms a frame, 245 ms of it on
//! the card, at the same draws, and stayed there under the budget (b2t1).
//! Raised to high, the targets are the last to go: the streamed textures'
//! heaps, which the layer can make again, go first.
//!
//! `CLANCY_TARGET_RESIDENCY=1` raises them, `0` leaves every allocation at
//! the default (normal). Off by default until measured.

use std::sync::LazyLock;

use windows::Win32::Graphics::Direct3D12::{
    D3D12_RESIDENCY_PRIORITY, D3D12_RESIDENCY_PRIORITY_HIGH, D3D12_RESOURCE_FLAG_ALLOW_DEPTH_STENCIL,
    D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET, D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS, D3D12_RESOURCE_FLAGS,
    ID3D12Device1, ID3D12Pageable,
};
use windows::core::Interface;

/// Whether the title's targets are raised ([`raise`]): `CLANCY_TARGET_RESIDENCY`.
pub(crate) fn enabled() -> bool {
    static ON: LazyLock<bool> = LazyLock::new(|| {
        let on = parse(std::env::var("CLANCY_TARGET_RESIDENCY").ok().as_deref());
        if on {
            tracing::info!(
                "residency: the title's render, depth and written targets at high priority \
                 (CLANCY_TARGET_RESIDENCY): the card's memory over its budget moves other allocations first"
            );
        }
        on
    });
    *ON
}

fn parse(value: Option<&str>) -> bool {
    matches!(value.map(str::trim), Some("1" | "on" | "true"))
}

/// Whether a texture of `flags` is a target: drawn into, a depth target, or
/// written by a pass.
pub(crate) fn is_target(flags: D3D12_RESOURCE_FLAGS) -> bool {
    flags.0
        & (D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET.0
            | D3D12_RESOURCE_FLAG_ALLOW_DEPTH_STENCIL.0
            | D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS.0)
        != 0
}

/// Raise `object` (a committed texture or a heap of targets) to high, when
/// [`enabled`]. A refusal is counted and said once: the allocation keeps
/// the default.
pub(crate) fn raise(device: &ID3D12Device1, object: &impl Interface) {
    if !enabled() {
        return;
    }
    let Ok(pageable) = object.cast::<ID3D12Pageable>() else { return };
    let objects = [Some(pageable)];
    let priorities: [D3D12_RESIDENCY_PRIORITY; 1] = [D3D12_RESIDENCY_PRIORITY_HIGH];
    // SAFETY: one live pageable and one priority, as the counts say.
    let set = unsafe { device.SetResidencyPriority(1, objects.as_ptr(), priorities.as_ptr()) };
    match set {
        Ok(()) => {
            RAISED.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        }
        Err(e) => {
            static SAID: std::sync::Once = std::sync::Once::new();
            SAID.call_once(|| tracing::warn!(error = %e, "residency: a target's priority was not set (said once)"));
        }
    }
}

static RAISED: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// Targets raised so far (logged at the upscaler's frame reset).
pub(crate) fn raised() -> u64 {
    RAISED.load(std::sync::atomic::Ordering::Relaxed)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_switch_is_off_unless_asked_for() {
        assert!(!parse(None));
        assert!(!parse(Some("0")));
        assert!(!parse(Some("")));
        assert!(parse(Some("1")));
        assert!(parse(Some(" on ")));
    }

    #[test]
    fn targets_are_what_is_drawn_into_or_written() {
        assert!(is_target(D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET));
        assert!(is_target(D3D12_RESOURCE_FLAG_ALLOW_DEPTH_STENCIL));
        assert!(is_target(D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS));
        assert!(!is_target(D3D12_RESOURCE_FLAGS(0)));
    }
}
