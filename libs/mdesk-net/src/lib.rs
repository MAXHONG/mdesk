// MDesk compatibility adapter for the optional version-check fingerprint.
// Use the same local interface API as hbb_common's existing fallback.
pub struct Interface {
    pub addr: String,
}

pub fn get_mac() -> Result<Interface, mac_address::MacAddressError> {
    let address = mac_address::get_mac_address()?;
    Ok(Interface {
        addr: address.map(|mac| mac.to_string()).unwrap_or_default(),
    })
}
