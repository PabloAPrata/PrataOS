use std::mem::MaybeUninit;
use std::os::fd::{AsRawFd, OwnedFd};
use std::str;

const MAGIC: &[u8; 4] = b"PRCR";
const VERSION: u16 = 1;
const HEADER_LEN: usize = 16;
const MIN_TOTAL_LEN: usize = 18;
const MAX_PASSWORD_LEN: usize = 1024;
const MAX_TOTAL_LEN: usize = HEADER_LEN + 2 * MAX_PASSWORD_LEN;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum ParseError {
    InvalidSize,
    InvalidMagic,
    UnsupportedVersion,
    InvalidFlags,
    InvalidLength,
    InvalidUtf8,
    InvalidControlCharacter,
    IdenticalPasswords,
}

// Intentionally has no Debug or Display implementation.
struct SecretBytes(Vec<u8>);

impl SecretBytes {
    fn new(bytes: &[u8]) -> Self {
        Self(bytes.to_vec())
    }

    fn as_str(&self) -> &str {
        // Construction occurs only after successful UTF-8 validation.
        str::from_utf8(&self.0).expect("validated PRCR UTF-8")
    }
}

impl Drop for SecretBytes {
    fn drop(&mut self) {
        if !self.0.is_empty() {
            // explicit_bzero is designed to resist dead-store elimination.
            unsafe {
                libc::explicit_bzero(self.0.as_mut_ptr().cast(), self.0.len());
            }
        }
    }
}

// Intentionally has no Debug, Display or Clone implementation.
pub(crate) struct CredentialPayload {
    user_password: SecretBytes,
    root_password: SecretBytes,
}

impl CredentialPayload {
    // Takes ownership so the original serialized buffer is also wiped,
    // including on every parsing error.
    pub(crate) fn parse(encoded: Vec<u8>) -> Result<Self, ParseError> {
        Self::parse_secret(SecretBytes(encoded))
    }

    fn parse_secret(encoded: SecretBytes) -> Result<Self, ParseError> {
        let bytes = &encoded.0;

        let user_end = validate_header(bytes, bytes.len())?;
        let expected_len = bytes.len();
        let user_bytes = &bytes[HEADER_LEN..user_end];
        let root_bytes = &bytes[user_end..expected_len];

        str::from_utf8(user_bytes).map_err(|_| ParseError::InvalidUtf8)?;
        str::from_utf8(root_bytes).map_err(|_| ParseError::InvalidUtf8)?;

        if contains_control(user_bytes) || contains_control(root_bytes) {
            return Err(ParseError::InvalidControlCharacter);
        }

        if user_bytes == root_bytes {
            return Err(ParseError::IdenticalPasswords);
        }

        Ok(Self {
            user_password: SecretBytes::new(user_bytes),
            root_password: SecretBytes::new(root_bytes),
        })
    }

    pub(crate) fn user_password(&self) -> &str {
        self.user_password.as_str()
    }

    pub(crate) fn root_password(&self) -> &str {
        self.root_password.as_str()
    }
}

fn validate_header(bytes: &[u8], total_len: usize) -> Result<usize, ParseError> {
    if bytes.len() < HEADER_LEN {
        return Err(ParseError::InvalidSize);
    }

    if !(MIN_TOTAL_LEN..=MAX_TOTAL_LEN).contains(&total_len) {
        return Err(ParseError::InvalidSize);
    }

    if &bytes[0..4] != MAGIC {
        return Err(ParseError::InvalidMagic);
    }

    let version = u16::from_le_bytes([bytes[4], bytes[5]]);
    if version != VERSION {
        return Err(ParseError::UnsupportedVersion);
    }

    let flags = u16::from_le_bytes([bytes[6], bytes[7]]);
    if flags != 0 {
        return Err(ParseError::InvalidFlags);
    }

    let user_len = u32::from_le_bytes(
        bytes[8..12]
            .try_into()
            .map_err(|_| ParseError::InvalidLength)?,
    ) as usize;

    let root_len = u32::from_le_bytes(
        bytes[12..16]
            .try_into()
            .map_err(|_| ParseError::InvalidLength)?,
    ) as usize;

    if !(1..=MAX_PASSWORD_LEN).contains(&user_len) || !(1..=MAX_PASSWORD_LEN).contains(&root_len) {
        return Err(ParseError::InvalidLength);
    }

    let expected_len = HEADER_LEN
        .checked_add(user_len)
        .and_then(|n| n.checked_add(root_len))
        .ok_or(ParseError::InvalidLength)?;

    if total_len != expected_len {
        return Err(ParseError::InvalidLength);
    }

    let user_end = HEADER_LEN + user_len;

    Ok(user_end)
}

fn contains_control(bytes: &[u8]) -> bool {
    bytes.iter().any(|byte| *byte < 0x20 || *byte == 0x7f)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) enum MemfdError {
    InvalidDescriptor,
    NotRegularFile,
    InvalidSize,
    MissingSeals,
    ReadFailed,
    Payload(ParseError),
}

fn ensure_cloexec(fd: i32) -> Result<(), MemfdError> {
    let flags = unsafe { libc::fcntl(fd, libc::F_GETFD) };
    if flags < 0 {
        return Err(MemfdError::InvalidDescriptor);
    }

    if flags & libc::FD_CLOEXEC == 0 {
        let result = unsafe { libc::fcntl(fd, libc::F_SETFD, flags | libc::FD_CLOEXEC) };
        if result < 0 {
            return Err(MemfdError::InvalidDescriptor);
        }
    }

    let verified = unsafe { libc::fcntl(fd, libc::F_GETFD) };
    if verified < 0 || verified & libc::FD_CLOEXEC == 0 {
        return Err(MemfdError::InvalidDescriptor);
    }

    Ok(())
}

fn pread_exact(fd: &OwnedFd, buffer: &mut [u8]) -> Result<(), MemfdError> {
    let mut offset = 0usize;

    while offset < buffer.len() {
        let result = unsafe {
            libc::pread(
                fd.as_raw_fd(),
                buffer[offset..].as_mut_ptr().cast(),
                buffer.len() - offset,
                offset as libc::off_t,
            )
        };

        if result < 0 {
            if std::io::Error::last_os_error().kind() == std::io::ErrorKind::Interrupted {
                continue;
            }
            return Err(MemfdError::ReadFailed);
        }

        if result == 0 {
            return Err(MemfdError::ReadFailed);
        }

        offset += result as usize;
    }

    Ok(())
}

fn inspect_sealed_memfd(fd: &OwnedFd) -> Result<usize, MemfdError> {
    let raw = fd.as_raw_fd();
    ensure_cloexec(raw)?;

    let mut metadata = MaybeUninit::<libc::stat>::uninit();

    if unsafe { libc::fstat(raw, metadata.as_mut_ptr()) } != 0 {
        return Err(MemfdError::InvalidDescriptor);
    }

    let metadata = unsafe { metadata.assume_init() };

    if metadata.st_mode & libc::S_IFMT != libc::S_IFREG {
        return Err(MemfdError::NotRegularFile);
    }

    let seals = unsafe { libc::fcntl(raw, libc::F_GET_SEALS) };

    if seals < 0 {
        return Err(MemfdError::InvalidDescriptor);
    }

    let required = libc::F_SEAL_WRITE | libc::F_SEAL_GROW | libc::F_SEAL_SHRINK | libc::F_SEAL_SEAL;

    if seals & required != required {
        return Err(MemfdError::MissingSeals);
    }

    // Obtain definitive metadata only after immutability is established.
    let mut metadata = MaybeUninit::<libc::stat>::uninit();

    if unsafe { libc::fstat(raw, metadata.as_mut_ptr()) } != 0 {
        return Err(MemfdError::InvalidDescriptor);
    }

    let metadata = unsafe { metadata.assume_init() };

    let size = usize::try_from(metadata.st_size).map_err(|_| MemfdError::InvalidSize)?;

    if !(MIN_TOTAL_LEN..=MAX_TOTAL_LEN).contains(&size) {
        return Err(MemfdError::InvalidSize);
    }

    // Read only the non-secret header before authorization.
    let mut header = [0u8; HEADER_LEN];

    pread_exact(fd, &mut header)?;

    validate_header(&header, size).map_err(MemfdError::Payload)?;

    Ok(size)
}

fn read_sealed_payload(fd: &OwnedFd, size: usize) -> Result<CredentialPayload, MemfdError> {
    let mut encoded = SecretBytes(vec![0u8; size]);

    pread_exact(fd, &mut encoded.0)?;

    CredentialPayload::parse_secret(encoded).map_err(MemfdError::Payload)
}

// Owns the validated descriptor while authorization is pending.
// No password buffers are allocated during construction.
pub(crate) struct SealedCredentials {
    fd: OwnedFd,
    size: usize,
}

impl SealedCredentials {
    pub(crate) fn new(fd: OwnedFd) -> Result<Self, MemfdError> {
        let size = inspect_sealed_memfd(&fd)?;

        Ok(Self { fd, size })
    }

    // The authorized caller must consume this only after Polkit approval.
    // Ownership guarantees descriptor cleanup on success and failure.
    pub(crate) fn read_after_authorization(self) -> Result<CredentialPayload, MemfdError> {
        read_sealed_payload(&self.fd, self.size)
    }
}

#[cfg(test)]
pub(crate) fn parse_sealed_memfd(fd: &OwnedFd) -> Result<CredentialPayload, MemfdError> {
    let size = inspect_sealed_memfd(fd)?;
    read_sealed_payload(fd, size)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;
    use std::os::fd::FromRawFd;
    use std::os::unix::net::UnixStream;

    fn required_seals() -> libc::c_int {
        libc::F_SEAL_WRITE | libc::F_SEAL_GROW | libc::F_SEAL_SHRINK | libc::F_SEAL_SEAL
    }

    fn create_memfd(data: &[u8], seals: libc::c_int, cloexec: bool) -> OwnedFd {
        let name = CString::new("prata-prcr-test").unwrap();

        let mut flags = libc::MFD_ALLOW_SEALING;
        if cloexec {
            flags |= libc::MFD_CLOEXEC;
        }

        let raw = unsafe { libc::memfd_create(name.as_ptr(), flags) };
        assert!(raw >= 0);

        let fd = unsafe { OwnedFd::from_raw_fd(raw) };

        let mut offset = 0;
        while offset < data.len() {
            let result = unsafe {
                libc::write(
                    fd.as_raw_fd(),
                    data[offset..].as_ptr().cast(),
                    data.len() - offset,
                )
            };

            assert!(result > 0);
            offset += result as usize;
        }

        if seals != 0 {
            let result = unsafe { libc::fcntl(fd.as_raw_fd(), libc::F_ADD_SEALS, seals) };
            assert_eq!(result, 0);
        }

        fd
    }

    fn encode(user: &[u8], root: &[u8]) -> Vec<u8> {
        let mut result = Vec::with_capacity(HEADER_LEN + user.len() + root.len());

        result.extend_from_slice(MAGIC);
        result.extend_from_slice(&VERSION.to_le_bytes());
        result.extend_from_slice(&0u16.to_le_bytes());
        result.extend_from_slice(&(user.len() as u32).to_le_bytes());
        result.extend_from_slice(&(root.len() as u32).to_le_bytes());
        result.extend_from_slice(user);
        result.extend_from_slice(root);

        result
    }

    fn expect_error(data: Vec<u8>, expected: ParseError) {
        assert!(matches!(
            CredentialPayload::parse(data),
            Err(actual) if actual == expected
        ));
    }

    #[test]
    fn accepts_valid_payload() {
        let parsed =
            CredentialPayload::parse(encode(b"fake-user-password", b"fake-root-password")).unwrap();

        assert_eq!(parsed.user_password(), "fake-user-password");
        assert_eq!(parsed.root_password(), "fake-root-password");
    }

    #[test]
    fn rejects_invalid_magic() {
        let mut data = encode(b"user", b"root");
        data[0] = b'X';
        expect_error(data, ParseError::InvalidMagic);
    }

    #[test]
    fn rejects_unknown_version() {
        let mut data = encode(b"user", b"root");
        data[4..6].copy_from_slice(&2u16.to_le_bytes());
        expect_error(data, ParseError::UnsupportedVersion);
    }

    #[test]
    fn rejects_nonzero_flags() {
        let mut data = encode(b"user", b"root");
        data[6..8].copy_from_slice(&1u16.to_le_bytes());
        expect_error(data, ParseError::InvalidFlags);
    }

    #[test]
    fn rejects_oversized_password() {
        let user = vec![b'u'; MAX_PASSWORD_LEN + 1];
        expect_error(encode(&user, b"root"), ParseError::InvalidLength);
    }

    #[test]
    fn rejects_truncated_payload() {
        let mut data = encode(b"user", b"root");
        data.pop();
        expect_error(data, ParseError::InvalidLength);
    }

    #[test]
    fn rejects_trailing_bytes() {
        let mut data = encode(b"user", b"root");
        data.push(b'X');
        expect_error(data, ParseError::InvalidLength);
    }

    #[test]
    fn rejects_invalid_utf8() {
        expect_error(encode(&[0xff], b"root"), ParseError::InvalidUtf8);
    }

    #[test]
    fn rejects_control_characters() {
        expect_error(
            encode(b"user\npassword", b"root"),
            ParseError::InvalidControlCharacter,
        );

        expect_error(
            encode(b"user", b"root\x7f"),
            ParseError::InvalidControlCharacter,
        );
    }

    #[test]
    fn rejects_identical_passwords() {
        expect_error(
            encode(b"same-password", b"same-password"),
            ParseError::IdenticalPasswords,
        );
    }

    #[test]
    fn accepts_maximum_password_size_in_bytes() {
        let user = vec![b'u'; MAX_PASSWORD_LEN];
        let parsed = CredentialPayload::parse(encode(&user, b"root")).unwrap();

        assert_eq!(parsed.user_password().len(), MAX_PASSWORD_LEN);
    }

    #[test]
    fn accepts_multibyte_utf8() {
        let user = "é".repeat(512);
        let parsed = CredentialPayload::parse(encode(user.as_bytes(), b"root")).unwrap();

        assert_eq!(parsed.user_password().as_bytes().len(), 1024);
    }

    #[test]
    fn rejects_payload_outside_total_size_limits() {
        expect_error(vec![0; MIN_TOTAL_LEN - 1], ParseError::InvalidSize);
        expect_error(vec![0; MAX_TOTAL_LEN + 1], ParseError::InvalidSize);
    }

    #[test]
    fn reads_sealed_memfd_with_pread_and_enforces_cloexec() {
        let mut data = encode(b"fake-user", b"fake-root");
        let fd = create_memfd(&data, required_seals(), false);

        // Move the shared file offset away from zero.
        assert_eq!(unsafe { libc::lseek(fd.as_raw_fd(), 5, libc::SEEK_SET) }, 5);

        let parsed = parse_sealed_memfd(&fd).unwrap();

        assert_eq!(parsed.user_password(), "fake-user");
        assert_eq!(parsed.root_password(), "fake-root");

        let flags = unsafe { libc::fcntl(fd.as_raw_fd(), libc::F_GETFD) };
        assert!(flags >= 0);
        assert_ne!(flags & libc::FD_CLOEXEC, 0);

        // pread must not change the shared file offset.
        assert_eq!(unsafe { libc::lseek(fd.as_raw_fd(), 0, libc::SEEK_CUR) }, 5);

        data.fill(0);
    }

    #[test]
    fn rejects_unsealed_memfd() {
        let fd = create_memfd(&encode(b"user", b"root"), 0, true);

        assert!(matches!(
            parse_sealed_memfd(&fd),
            Err(MemfdError::MissingSeals)
        ));
    }

    #[test]
    fn rejects_incompletely_sealed_memfd() {
        let seals = required_seals() & !libc::F_SEAL_SEAL;
        let fd = create_memfd(&encode(b"user", b"root"), seals, true);

        assert!(matches!(
            parse_sealed_memfd(&fd),
            Err(MemfdError::MissingSeals)
        ));
    }

    #[test]
    fn rejects_non_regular_descriptor() {
        let (stream, _peer) = UnixStream::pair().unwrap();
        let fd: OwnedFd = stream.into();

        assert!(matches!(
            parse_sealed_memfd(&fd),
            Err(MemfdError::NotRegularFile)
        ));
    }

    #[test]
    fn rejects_memfd_outside_size_limits() {
        let short = vec![b'x'; MIN_TOTAL_LEN - 1];
        let short_fd = create_memfd(&short, required_seals(), true);

        assert!(matches!(
            parse_sealed_memfd(&short_fd),
            Err(MemfdError::InvalidSize)
        ));

        let oversized = vec![b'x'; MAX_TOTAL_LEN + 1];
        let large_fd = create_memfd(&oversized, required_seals(), true);

        assert!(matches!(
            parse_sealed_memfd(&large_fd),
            Err(MemfdError::InvalidSize)
        ));
    }

    #[test]
    fn rejects_malformed_payload_inside_valid_sealed_memfd() {
        let mut data = encode(b"user", b"root");
        data[0] = b'X';

        let fd = create_memfd(&data, required_seals(), true);

        assert!(matches!(
            parse_sealed_memfd(&fd),
            Err(MemfdError::Payload(ParseError::InvalidMagic))
        ));

        data.fill(0);
    }

    #[test]
    fn validates_header_without_parsing_passwords() {
        let data = encode(&[0xff], b"qa-root");
        let fd = create_memfd(&data, required_seals(), true);

        // Invalid UTF-8 is deliberately not inspected at this stage.
        let pending = SealedCredentials::new(fd).unwrap();

        assert!(matches!(
            pending.read_after_authorization(),
            Err(MemfdError::Payload(ParseError::InvalidUtf8))
        ));
    }

    #[test]
    fn rejects_invalid_header_before_authorization() {
        let mut data = encode(b"qa-user", b"qa-root");
        data[0] = b'X';

        let fd = create_memfd(&data, required_seals(), true);

        assert!(matches!(
            SealedCredentials::new(fd),
            Err(MemfdError::Payload(ParseError::InvalidMagic))
        ));
    }

    #[test]
    fn reads_valid_credentials_after_authorization() {
        let data = encode(b"qa-user", b"qa-root");
        let fd = create_memfd(&data, required_seals(), true);

        let pending = SealedCredentials::new(fd).unwrap();
        let payload = pending.read_after_authorization().unwrap();

        assert!(payload.user_password() == "qa-user");
        assert!(payload.root_password() == "qa-root");
    }
}
