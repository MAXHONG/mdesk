use super::PUBLIC_SERVER;
use base::message_proto::{message, Message};
use hbb_common::{
    base64::{engine::general_purpose::STANDARD, Engine},
    config::{Config, LocalConfig, PeerConfig, RELAY_PORT, RENDEZVOUS_PORT, RENDEZVOUS_SERVERS},
    futures::{future::join, stream, StreamExt},
    protobuf::Message as _,
    rendezvous_proto::*,
    socket_client::{check_port, connect_tcp, connect_tcp_local},
    tokio::time::{timeout, Duration},
};
use std::{
    collections::{HashMap, HashSet},
    net::{IpAddr, SocketAddr},
    sync::{Mutex, OnceLock},
    time::Instant,
};

const LOOKUP_MS: u64 = 3500;

// Use the same default port as Client::start. A direct address has no ID server.
fn direct_target(id: &str) -> Option<String> {
    let addr = if let Ok(ip) = id.parse::<IpAddr>() {
        SocketAddr::new(ip, (RELAY_PORT + 1) as u16)
    } else if let Ok(addr) = id.parse::<SocketAddr>() {
        addr
    } else {
        let (host, port) = id.rsplit_once(':')?;
        return (host.len() <= 253
            && host.to_ascii_lowercase().ends_with(".ts.net")
            && port.parse::<u16>().ok()? != 0
            && hbb_common::is_domain_port_str(id))
        .then(|| id.to_owned());
    };
    let ip = addr.ip();
    if addr.port() == 0 || ip.is_unspecified() || ip.is_multicast() || ip.is_loopback() {
        return None;
    }
    match ip {
        IpAddr::V4(v) if v.is_link_local() || v.is_broadcast() => None,
        IpAddr::V6(v) if v.to_ipv4().is_some() || v.segments()[0] & 0xffc0 == 0xfe80 => None,
        _ => Some(addr.to_string()),
    }
}

async fn direct_status(target: &str) -> Option<bool> {
    let mut socket = match connect_tcp_local(target, None, 1500).await {
        Ok(socket) => socket,
        Err(err) => {
            let err = err.downcast_ref::<std::io::Error>()?;
            return (err.kind() == std::io::ErrorKind::ConnectionRefused).then_some(false);
        }
    };
    // Direct servers speak first. Never send a login request or trust a TCP accept alone.
    socket.set_max_packet_length(4096);
    let frame = socket.next().await?.ok()?;
    match Message::parse_from_bytes(&frame).ok()?.union? {
        message::Union::Hash(h) if !h.challenge.is_empty() => Some(true),
        _ => None,
    }
}

async fn direct_states(ids: Vec<(String, String)>) -> Vec<(String, Option<bool>)> {
    if ids.is_empty() {
        return Vec::new();
    }
    type Cache = HashMap<String, (Instant, Option<bool>)>;
    static CACHE: OnceLock<Mutex<Cache>> = OnceLock::new();
    let cache = CACHE.get_or_init(Default::default);
    let mut results = Vec::new();
    let mut pending = HashMap::<String, Vec<String>>::new();
    // Synced contacts and autocomplete suggestions cannot authorize background connections.
    // Throttle checks because a peer may audit every incoming TCP connection.
    if let Ok(mut entries) = cache.lock() {
        entries.retain(|_, (at, _)| at.elapsed() < Duration::from_secs(30));
        for (id, target) in ids {
            if !PeerConfig::exists(&id) {
                results.push((id, None));
            } else if let Some((_, state)) = entries.get(&target) {
                results.push((id, *state));
            } else if (pending.len() >= 8 && !pending.contains_key(&target))
                || PeerConfig::load(&id).info.platform.is_empty()
            {
                results.push((id, None));
            } else {
                pending.entry(target).or_default().push(id);
            }
        }
    }
    let mut checks = stream::iter(pending)
        .map(|(target, ids)| async move {
            let state = timeout(Duration::from_millis(1700), direct_status(&target))
                .await
                .ok()
                .flatten();
            (target, ids, state)
        })
        .buffer_unordered(4);
    while let Some((target, ids, state)) = checks.next().await {
        if let Ok(mut entries) = cache.lock() {
            entries.insert(target, (Instant::now(), state));
        }
        results.extend(ids.into_iter().map(|id| (id, state)));
    }
    results
}

fn endpoint(server: &str) -> Option<String> {
    let server = server.to_ascii_lowercase();
    let address = if server.ends_with(']') {
        format!("{server}:{RENDEZVOUS_PORT}")
    } else {
        check_port(&server, RENDEZVOUS_PORT)
    };
    let (host, port) = address.rsplit_once(':')?;
    let port = port.parse::<u16>().ok()?;
    if port < 2 || host.is_empty() || host.len() > 253 {
        return None;
    }
    if let Some(ip) = host.strip_prefix('[').and_then(|s| s.strip_suffix(']')) {
        ip.parse::<std::net::Ipv6Addr>().ok()?;
    } else if host.split('.').any(|label| {
        label.is_empty()
            || label.len() > 63
            || label.starts_with('-')
            || label.ends_with('-')
            || !label
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'-')
    }) {
        return None;
    }
    Some(format!("{host}:{port}"))
}

// History (including synced contacts) is not a list of trusted servers.
// Only look up explicit destinations the user has actually configured.
fn saved_servers(data: &str) -> HashSet<String> {
    let Ok(obj) = serde_json::from_str::<serde_json::Value>(data) else {
        return HashSet::new();
    };
    if obj["version"] != 1 {
        return HashSet::new();
    }
    obj["servers"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|item| {
            let key = item["key"].as_str()?;
            if key.len() != 44 || STANDARD.decode(key).ok()?.len() != 32 {
                return None;
            }
            endpoint(item["host"].as_str()?)
        })
        .collect()
}

fn route<'a>(
    original: &'a str,
    primary: Option<&str>,
    saved: &HashSet<String>,
) -> Option<(String, &'a str)> {
    let (id, server) = match original.split_once('@') {
        None => (original, primary?.to_owned()),
        Some((id, target)) => {
            let host = target.split('?').next()?;
            if host == PUBLIC_SERVER {
                (id, endpoint(RENDEZVOUS_SERVERS.first()?)?)
            } else {
                let addr = endpoint(host)?;
                if Some(addr.as_str()) != primary && !saved.contains(&addr) {
                    return None;
                }
                (id, addr)
            }
        }
    };
    let id = crate::ui_interface::handle_relay_id(id);
    if id.is_empty()
        || !id
            .chars()
            .all(|c| c.is_alphanumeric() || matches!(c, '_' | '-'))
    {
        return None;
    }
    Some((server, id))
}

async fn lookup(server: &str, local_id: String, peers: Vec<String>) -> Option<Vec<u8>> {
    let (host, port) = server.rsplit_once(':')?;
    let port = port.parse::<u16>().ok()?.checked_sub(1)?;
    let mut socket = connect_tcp(format!("{host}:{port}"), LOOKUP_MS)
        .await
        .ok()?;
    let required = peers.len().div_ceil(8);
    let mut msg = RendezvousMessage::new();
    msg.set_online_request(OnlineRequest {
        id: local_id,
        peers,
        ..Default::default()
    });
    socket.send(&msg).await.ok()?;
    for _ in 0..2 {
        let msg = crate::get_next_nonkeyexchange_msg(&mut socket, Some(LOOKUP_MS)).await?;
        if let Some(rendezvous_message::Union::OnlineResponse(reply)) = msg.union {
            return (reply.states.len() >= required).then(|| reply.states.to_vec());
        }
    }
    None
}

async fn query(
    ids: Vec<String>,
    primary: Option<String>,
    saved: HashSet<String>,
) -> (Vec<String>, Vec<String>, Vec<String>) {
    let (mut online, mut offline, mut unknown) = (vec![], vec![], vec![]);
    let mut groups = HashMap::<String, Vec<(String, String)>>::new();
    for original in ids {
        // The existing Flutter event uses comma-separated lists.
        if original.contains(',') || original.is_empty() {
            continue;
        }
        if let Some((server, id)) = route(&original, primary.as_deref(), &saved) {
            groups
                .entry(server)
                .or_default()
                .push((id.to_owned(), original));
        } else {
            unknown.push(original);
        }
    }
    let mut requests = stream::iter(groups)
        .map(|(server, members)| {
            // Secondary servers only need the IDs they own, not our local identity.
            let local_id = if Some(&server) == primary.as_ref() {
                Config::get_id()
            } else {
                String::new()
            };
            async move {
                let peers = members.iter().map(|(id, _)| id.clone()).collect();
                let result = timeout(
                    Duration::from_millis(LOOKUP_MS),
                    lookup(&server, local_id, peers),
                )
                .await;
                (members, result.ok().flatten())
            }
        })
        .buffer_unordered(4);
    while let Some((members, states)) = requests.next().await {
        for (i, (_, original)) in members.into_iter().enumerate() {
            match states.as_ref().and_then(|bits| bits.get(i / 8)) {
                Some(byte) if byte & (0x80 >> (i % 8)) != 0 => online.push(original),
                Some(_) => offline.push(original),
                None => unknown.push(original),
            }
        }
    }
    (online, offline, unknown)
}

pub async fn query_online_states<F: FnOnce(Vec<String>, Vec<String>, Vec<String>)>(
    mut ids: Vec<String>,
    f: F,
) {
    let mut direct = Vec::new();
    ids.retain(|id| {
        if let Some(target) = direct_target(id) {
            direct.push((id.clone(), target));
            return false;
        }
        true
    });
    let by_id = async {
        if ids.is_empty() {
            return (vec![], vec![], vec![]);
        }
        let (primary, _, _) = crate::get_rendezvous_server(1000).await;
        let saved = saved_servers(&LocalConfig::get_option("mdesk-destinations-v1"));
        query(ids, endpoint(&primary), saved).await
    };
    let ((mut online, mut offline, mut unknown), states) = join(by_id, direct_states(direct)).await;
    for (id, state) in states {
        match state {
            Some(true) => online.push(id),
            Some(false) => offline.push(id),
            None => unknown.push(id),
        }
    }
    f(online, offline, unknown);
}

#[cfg(test)]
mod tests {
    use super::*;
    use hbb_common::{tcp::FramedStream, tokio, ResultType};

    #[test]
    fn direct_history_addresses_keep_their_own_ports() {
        for (id, target) in [
            ("100.72.0.8", "100.72.0.8:21118"),
            ("100.72.0.8:32222", "100.72.0.8:32222"),
            ("fd7a:115c:a1e0::1", "[fd7a:115c:a1e0::1]:21118"),
            ("pc.example.ts.net:21118", "pc.example.ts.net:21118"),
        ] {
            assert_eq!(direct_target(id).as_deref(), Some(target));
        }
        for id in [
            "123456",
            "123456@host:21116",
            "100.72.0.8:0",
            "127.0.0.1",
            "169.254.1.2",
            "host:22",
        ] {
            assert!(direct_target(id).is_none());
        }
    }

    #[tokio::test]
    async fn only_a_direct_server_greeting_is_online_and_no_login_is_sent() -> ResultType<()> {
        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await?;
        let addr = listener.local_addr()?.to_string();
        for valid in [true, false] {
            let server = async {
                let (socket, peer) = listener.accept().await?;
                let mut stream = FramedStream::from(socket, peer);
                let mut greeting = Message::new();
                if valid {
                    greeting.mut_hash().challenge = "test".into();
                } else {
                    greeting.mut_misc().set_close_reason("wrong service".into());
                }
                stream.send(&greeting).await?;
                assert!(stream.next().await.is_none());
                Ok::<_, hbb_common::anyhow::Error>(())
            };
            let (served, state) =
                timeout(Duration::from_secs(3), join(server, direct_status(&addr))).await?;
            served?;
            assert_eq!(state, valid.then_some(true));
        }
        drop(listener);
        assert_eq!(direct_status(&addr).await, Some(false));
        Ok(())
    }

    #[test]
    fn route_preserves_namespace_and_strips_connection_options() {
        let main = Some("main.example:23116");
        let saved = saved_servers(
            r#"{"version":1,"servers":[{"host":"old.example:21116","key":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="}]}"#,
        );
        assert_eq!(
            route("123456", main, &saved),
            Some(("main.example:23116".into(), "123456"))
        );
        assert_eq!(
            route("123456/r@OLD.example?key=test", main, &saved),
            Some(("old.example:21116".into(), "123456"))
        );
        assert_eq!(
            route("123456@old.example:21116", None, &saved),
            Some(("old.example:21116".into(), "123456"))
        );
        assert_eq!(route("123456@old.example:22116", main, &saved), None);
        assert_eq!(route("123456@old.example.evil", main, &saved), None);
        assert_eq!(route("123456@old.example@main.example", main, &saved), None);
        assert_eq!(
            route("123456@old.example", main, &saved_servers("broken")),
            None
        );
        assert_eq!(endpoint("[::1]:23116").as_deref(), Some("[::1]:23116"));
        assert!(endpoint("host:1").is_none());
    }
}
