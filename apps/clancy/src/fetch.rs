//! `clancy fetch` and `clancy unzip`: the downloads and the archives of the launcher and of
//! `install-deps`, done here and not in their PowerShell. A script that downloads with
//! `Net.WebClient` / `Invoke-WebRequest`, unpacks archives and replaces files is what antivirus
//! heuristics take for a downloader (Kaspersky named the launcher `HEUR:Trojan.PowerShell.Agent`);
//! the scripts now ask this executable instead, and keep their own checks (the SHA-256 of each
//! file, the publishers' signatures).
//!
//! `fetch` downloads one `https` address to a file with WinHTTP (the system's proxy settings),
//! following redirects, into `<file>.part` renamed at the end; `--location` prints where the
//! address redirects to without following it (a release page's latest version), `--size` the
//! length a `HEAD` gives. `unzip` extracts an archive, or the members named, with the system's
//! `tar.exe` (Windows 10 1803 and later read zip archives).

use std::io::Write;
use std::path::Path;

use anyhow::{Context, Result, bail};
use windows_sys::Win32::Networking::WinHttp::*;

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(std::iter::once(0)).collect()
}

/// A WinHTTP handle, closed when dropped.
struct Handle(*mut core::ffi::c_void);

impl Drop for Handle {
    fn drop(&mut self) {
        if !self.0.is_null() {
            // SAFETY: a handle WinHTTP gave, closed once.
            unsafe { WinHttpCloseHandle(self.0) };
        }
    }
}

fn last_error(what: &str) -> anyhow::Error {
    anyhow::anyhow!("{what} failed ({})", std::io::Error::last_os_error())
}

/// The host, port and path (with the query) of an `https` address.
fn split(url: &str) -> Result<(String, u16, String)> {
    let rest = url.strip_prefix("https://").context("only https addresses are fetched")?;
    let (authority, path) = match rest.find('/') {
        Some(at) => (&rest[..at], &rest[at..]),
        None => (rest, "/"),
    };
    if authority.is_empty() || authority.contains('@') {
        bail!("no host in {url}");
    }
    let (host, port) = match authority.rsplit_once(':') {
        Some((h, p)) => (h, p.parse::<u16>().with_context(|| format!("port of {url}"))?),
        None => (authority, INTERNET_DEFAULT_HTTPS_PORT),
    };
    Ok((host.to_owned(), port, path.to_owned()))
}

/// A request sent and answered: its status, and the handles that keep it.
struct Answer {
    _session: Handle,
    _connection: Handle,
    request: Handle,
    status: u32,
}

fn ask(url: &str, verb: &str, follow: bool) -> Result<Answer> {
    let (host, port, path) = split(url)?;
    let agent = wide(concat!("Clancy/", env!("CARGO_PKG_VERSION")));
    // SAFETY: terminated strings that outlive each call; handles kept in `Handle`s.
    unsafe {
        let session = Handle(WinHttpOpen(agent.as_ptr(), WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, std::ptr::null(), std::ptr::null(), 0));
        if session.0.is_null() {
            return Err(last_error("WinHttpOpen"));
        }
        let host_w = wide(&host);
        let connection = Handle(WinHttpConnect(session.0, host_w.as_ptr(), port, 0));
        if connection.0.is_null() {
            return Err(last_error("WinHttpConnect"));
        }
        let (verb_w, path_w) = (wide(verb), wide(&path));
        let request = Handle(WinHttpOpenRequest(
            connection.0,
            verb_w.as_ptr(),
            path_w.as_ptr(),
            std::ptr::null(),
            std::ptr::null(),
            std::ptr::null(),
            WINHTTP_FLAG_SECURE,
        ));
        if request.0.is_null() {
            return Err(last_error("WinHttpOpenRequest"));
        }
        if !follow {
            let never: u32 = WINHTTP_OPTION_REDIRECT_POLICY_NEVER;
            WinHttpSetOption(request.0, WINHTTP_OPTION_REDIRECT_POLICY, (&raw const never).cast(), size_of::<u32>() as u32);
        }
        if WinHttpSendRequest(request.0, std::ptr::null(), 0, std::ptr::null(), 0, 0, 0) == 0 {
            return Err(last_error(&format!("the request to {host}")));
        }
        if WinHttpReceiveResponse(request.0, std::ptr::null_mut()) == 0 {
            return Err(last_error(&format!("the answer of {host}")));
        }
        let status = number_header(&request, WINHTTP_QUERY_STATUS_CODE).unwrap_or(0);
        Ok(Answer { _session: session, _connection: connection, request, status })
    }
}

fn number_header(request: &Handle, which: u32) -> Option<u32> {
    let mut value = 0u32;
    let mut size = size_of::<u32>() as u32;
    // SAFETY: a request answered; a u32 of its size.
    let ok = unsafe {
        WinHttpQueryHeaders(request.0, which | WINHTTP_QUERY_FLAG_NUMBER, std::ptr::null(), (&raw mut value).cast(), &mut size, std::ptr::null_mut())
    } != 0;
    ok.then_some(value)
}

fn text_header(request: &Handle, which: u32) -> Option<String> {
    let mut buf = vec![0u16; 4096];
    let mut size = (buf.len() * 2) as u32;
    // SAFETY: a request answered; a buffer of `size` bytes.
    let ok = unsafe { WinHttpQueryHeaders(request.0, which, std::ptr::null(), buf.as_mut_ptr().cast(), &mut size, std::ptr::null_mut()) } != 0;
    ok.then(|| String::from_utf16_lossy(&buf[..size as usize / 2]))
}

/// `clancy fetch`.
pub fn run(url: &str, out: Option<&Path>, location: bool, size: bool) -> Result<()> {
    if location {
        let answer = ask(url, "GET", false)?;
        let to = text_header(&answer.request, WINHTTP_QUERY_LOCATION)
            .with_context(|| format!("{url} answered {} without a redirect", answer.status))?;
        println!("{to}");
        return Ok(());
    }
    if size {
        let answer = ask(url, "HEAD", true)?;
        if answer.status != 200 {
            bail!("{url} answered {}", answer.status);
        }
        println!("{}", text_header(&answer.request, WINHTTP_QUERY_CONTENT_LENGTH).unwrap_or_default().trim());
        return Ok(());
    }
    let out = out.context("a file to write the download to")?;
    let answer = ask(url, "GET", true)?;
    if answer.status != 200 {
        bail!("{url} answered {}", answer.status);
    }
    let part = out.with_extension(match out.extension() {
        Some(e) => format!("{}.part", e.to_string_lossy()),
        None => "part".to_owned(),
    });
    let mut file = std::io::BufWriter::new(std::fs::File::create(&part).with_context(|| format!("creating {}", part.display()))?);
    let mut buf = vec![0u8; 1 << 16];
    loop {
        let mut read = 0u32;
        // SAFETY: a request answered; a buffer of its length.
        if unsafe { WinHttpReadData(answer.request.0, buf.as_mut_ptr().cast(), buf.len() as u32, &mut read) } == 0 {
            drop(file);
            let _ = std::fs::remove_file(&part);
            return Err(last_error(&format!("reading {url}")));
        }
        if read == 0 {
            break;
        }
        file.write_all(&buf[..read as usize])?;
    }
    file.flush()?;
    drop(file);
    std::fs::rename(&part, out).with_context(|| format!("renaming {} to {}", part.display(), out.display()))?;
    Ok(())
}

/// `clancy unzip`: the archive (or the members named) into `dir` with the system's `tar.exe`.
pub fn unzip(archive: &Path, dir: &Path, members: &[String]) -> Result<()> {
    std::fs::create_dir_all(dir).with_context(|| format!("creating {}", dir.display()))?;
    let system = std::env::var_os("SystemRoot").map_or_else(|| "C:\\Windows".into(), std::path::PathBuf::from);
    let tar = system.join("System32").join("tar.exe");
    let status = std::process::Command::new(&tar)
        .arg("-xf")
        .arg(archive)
        .arg("-C")
        .arg(dir)
        .args(members)
        .status()
        .with_context(|| format!("running {}", tar.display()))?;
    if !status.success() {
        bail!("tar could not extract {} ({status})", archive.display());
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::split;

    #[test]
    fn only_https_addresses_with_a_host_are_taken() {
        assert_eq!(split("https://github.com/a/b?x=1").unwrap(), ("github.com".into(), 443, "/a/b?x=1".into()));
        assert_eq!(split("https://example.org:8443").unwrap(), ("example.org".into(), 8443, "/".into()));
        assert!(split("http://github.com/a").is_err());
        assert!(split("https:///a").is_err());
        assert!(split("https://user@host/a").is_err());
    }
}
