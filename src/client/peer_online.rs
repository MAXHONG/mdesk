use super::PUBLIC_SERVER;
use hbb_common::{
    base64::{engine::general_purpose::STANDARD, Engine},
    config::{Config, LocalConfig, RENDEZVOUS_PORT, RENDEZVOUS_SERVERS},
    futures::{stream, StreamExt},
    rendezvous_proto::*,
    socket_client::{check_port, connect_tcp},
    tokio::time::{timeout, Duration},
};
use std::collections::{HashMap, HashSet};

const LOOKUP_MS: u64 = 3500;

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
    ids: Vec<String>,
    f: F,
) {
    let (primary, _, _) = crate::get_rendezvous_server(1000).await;
    let saved = saved_servers(&LocalConfig::get_option("mdesk-destinations-v1"));
    let (online, offline, unknown) = query(ids, endpoint(&primary), saved).await;
    f(online, offline, unknown);
}

#[cfg(test)]
mod tests {
    use super::*;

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
