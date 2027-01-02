//! Operating-system strings seen as bytes, so that ASCII text in them can be
//! found and cut off without converting the rest.
//!
//! On Unix the bytes are the string itself, whatever they hold. Elsewhere they
//! are its UTF-8 text, which only a string that is valid Unicode has.

use std::ffi::{OsStr, OsString};

/// The bytes of `text`, or `None` where it has no byte form.
#[cfg(unix)]
pub(crate) fn as_bytes(text: &OsStr) -> Option<&[u8]> {
    Some(std::os::unix::ffi::OsStrExt::as_bytes(text))
}

/// The bytes of `text`, or `None` where it has no byte form.
#[cfg(not(unix))]
pub(crate) fn as_bytes(text: &OsStr) -> Option<&[u8]> {
    text.to_str().map(str::as_bytes)
}

/// The string whose bytes are `bytes`, or `None` where they form none.
#[cfg(unix)]
pub(crate) fn from_bytes(bytes: Vec<u8>) -> Option<OsString> {
    Some(std::os::unix::ffi::OsStringExt::from_vec(bytes))
}

/// The string whose bytes are `bytes`, or `None` where they form none.
#[cfg(not(unix))]
pub(crate) fn from_bytes(bytes: Vec<u8>) -> Option<OsString> {
    String::from_utf8(bytes).ok().map(OsString::from)
}

/// What follows `prefix` in `text`; `None` when `text` does not start with it
/// or has no byte form.
pub(crate) fn strip_prefix(text: &OsStr, prefix: &str) -> Option<OsString> {
    let rest = as_bytes(text)?.strip_prefix(prefix.as_bytes())?;
    from_bytes(rest.to_vec())
}

/// `text` with each `character`, which is ASCII, written twice.
#[cfg(windows)]
pub(crate) fn doubling(text: &OsStr, character: u8) -> OsString {
    use std::os::windows::ffi::{OsStrExt, OsStringExt};
    let units: Vec<u16> = text.encode_wide().collect();
    OsString::from_wide(&doubled(&units, u16::from(character)))
}

/// `text` with each `character`, which is ASCII, written twice; `text` itself
/// where it has no byte form.
#[cfg(not(windows))]
pub(crate) fn doubling(text: &OsStr, character: u8) -> OsString {
    as_bytes(text)
        .and_then(|bytes| from_bytes(doubled(bytes, character)))
        .unwrap_or_else(|| text.to_os_string())
}

fn doubled<T: Copy + PartialEq>(units: &[T], unit: T) -> Vec<T> {
    units
        .iter()
        .flat_map(|&each| std::iter::repeat_n(each, if each == unit { 2 } else { 1 }))
        .collect()
}
