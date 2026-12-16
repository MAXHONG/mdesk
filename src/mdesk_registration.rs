//! MDesk 1.0 extension. Only an authenticated v1 handshake may request a
//! signature. The device secret never goes on the wire.
use hbb_common::{
    anyhow::Context,
    bail,
    protobuf::UnknownValueRef,
    rendezvous_proto::{KxParams, RegisterPk},
    sodiumoxide::crypto::sign,
    ResultType,
};

const FIELD: u32 = 51001;

pub(crate) fn advertised(params: &KxParams) -> bool {
    params.version == 1
        && matches!(
            params.special_fields.unknown_fields().get(FIELD),
            Some(UnknownValueRef::Varint(1))
        )
}

#[derive(Clone)]
pub(crate) struct RegistrationBinding {
    server: [u8; 32],
    client: [u8; 32],
}

impl RegistrationBinding {
    pub(crate) fn new(server: [u8; 32], client: &[u8]) -> ResultType<Self> {
        Ok(Self {
            server,
            client: client.try_into().context("Invalid registration key length")?,
        })
    }

    pub(crate) fn attach(&self, device: &mut RegisterPk, secret: &[u8]) -> ResultType<()> {
        let sk = sign::SecretKey::from_slice(secret).context("Missing MDesk device key")?;
        if sk.public_key().0[..] != device.pk[..] {
            bail!("MDesk identity changed during registration");
        }
        let mut transcript = b"MDesk/registration/v1\0".to_vec();
        for part in [
            &self.server[..],
            &self.client[..],
            device.id.as_bytes(),
            &device.uuid[..],
            &device.pk[..],
        ] {
            transcript.extend_from_slice(&(part.len() as u32).to_be_bytes());
            transcript.extend_from_slice(part);
        }
        let sig = sign::sign_detached(&transcript, &sk);
        device.special_fields.mut_unknown_fields().add_length_delimited(
            FIELD, sig.to_bytes().to_vec(),
        );
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn registration_requires_an_explicit_capability_and_matching_device_key() {
        hbb_common::sodiumoxide::init().unwrap();
        let mut params = KxParams::default();
        assert!(!advertised(&params));
        params.special_fields.mut_unknown_fields().add_varint(FIELD, 1);
        assert!(!advertised(&params));
        params.version = 1;
        assert!(advertised(&params));
        let (pk, secret) = sign::gen_keypair();
        let (_, wrong_secret) = sign::gen_keypair();
        let mut device = RegisterPk {
            id: "1234500001".into(),
            pk: pk.0.to_vec().into(),
            uuid: b"isolated".to_vec().into(),
            ..Default::default()
        };
        let session = RegistrationBinding::new([2; 32], &[3; 32]).unwrap();
        assert!(session.attach(&mut device, &wrong_secret.0).is_err());
        session.attach(&mut device, &secret.0).unwrap();
        assert!(matches!(device.special_fields.unknown_fields().get(FIELD),
            Some(UnknownValueRef::LengthDelimited(bytes)) if bytes.len() == 64));
    }
}
