//! Páginas pedidas pelo usuário ou por um agente só saem para a internet pública.
//!
//! Um site pode responder com um desvio, ou com um nome que aponta para o roteador ou
//! para um programa deste computador. A conferência é no endereço final, a cada salto.

use reqwest::{
    Client, ClientBuilder, Url,
    dns::{Addrs, Name, Resolve, Resolving},
    redirect::Policy,
};
use std::{
    net::{IpAddr, Ipv4Addr, SocketAddr},
    sync::Arc,
};

const SALTOS: usize = 5;
pub const RECUSA: &str =
    "Esse endereço é deste computador ou da sua rede, e não da internet. Por segurança, não abro.";

fn v4(i: Ipv4Addr) -> bool {
    let [a, b, c, _] = i.octets();
    !(i.is_private()
        || i.is_loopback()
        || i.is_link_local()
        || i.is_unspecified()
        || i.is_broadcast()
        || i.is_multicast()
        || i.is_documentation()
        || a == 0
        || a >= 240
        || (a == 100 && (64..128).contains(&b))
        || (a == 198 && (b == 18 || b == 19))
        || (a == 192 && b == 0 && c == 0))
}

pub fn publico(ip: IpAddr) -> bool {
    match ip {
        IpAddr::V4(i) => v4(i),
        IpAddr::V6(i) => {
            if let Some(d) = i.to_ipv4_mapped() {
                return v4(d);
            }
            let s = i.segments();
            // Só a faixa da internet, sem os que carregam um endereço antigo por dentro.
            (s[0] & 0xe000) == 0x2000
                && s[0] != 0x2002
                && !(s[0] == 0x2001 && (s[1] == 0 || s[1] == 0xdb8))
        }
    }
}

/// Só os testes, que sobem um site neste computador, ligam isto.
fn local_liberado() -> bool {
    std::env::var_os("EQUIPE_CLAUDIO_REDE_LOCAL").is_some_and(|v| v == "1")
}

/// Um endereço escrito em números não passa pela procura do nome.
pub fn pode(u: &Url) -> bool {
    if !matches!(u.scheme(), "http" | "https") {
        return false;
    }
    let casa = u.host_str().unwrap_or_default();
    match casa.trim_matches(['[', ']']).parse::<IpAddr>() {
        Ok(ip) => publico(ip) || local_liberado(),
        Err(_) => !casa.is_empty(),
    }
}

struct Publicos;

impl Resolve for Publicos {
    fn resolve(&self, nome: Name) -> Resolving {
        let casa = nome.as_str().to_owned();
        Box::pin(async move {
            let todos = tokio::net::lookup_host((casa.as_str(), 0)).await?;
            let bons: Vec<SocketAddr> = todos
                .filter(|a| publico(a.ip()) || local_liberado())
                .collect();
            if bons.is_empty() {
                return Err(RECUSA.into());
            }
            Ok(Box::new(bons.into_iter()) as Addrs)
        })
    }
}

/// Um cliente que não alcança este computador nem a rede da casa.
pub fn cliente(c: ClientBuilder) -> reqwest::Result<Client> {
    c.no_proxy()
        .dns_resolver(Arc::new(Publicos))
        .redirect(Policy::custom(|t| {
            if t.previous().len() > SALTOS {
                t.error("O site desvia vezes demais.")
            } else if pode(t.url()) {
                t.follow()
            } else {
                t.error(RECUSA)
            }
        }))
        .build()
}

/// O motivo de verdade costuma vir embrulhado em outros erros.
pub fn recusou(e: &reqwest::Error) -> bool {
    let mut atual = std::error::Error::source(e);
    while let Some(x) = atual {
        if x.to_string().contains(RECUSA) {
            return true;
        }
        atual = x.source();
    }
    false
}

#[cfg(test)]
mod testes {
    use super::*;

    #[test]
    fn so_a_internet_publica() {
        for ruim in [
            "127.0.0.1",
            "10.0.0.5",
            "192.168.1.1",
            "172.20.0.1",
            "169.254.169.254",
            "100.64.0.1",
            "0.0.0.0",
            "::1",
            "fe80::1",
            "fd00::1",
            "::ffff:127.0.0.1",
            "64:ff9b::7f00:1",
            "2002:7f00:1::",
        ] {
            assert!(!publico(ruim.parse().unwrap()), "{ruim}");
        }
        for bom in ["8.8.8.8", "200.147.3.157", "2606:4700::1111"] {
            assert!(publico(bom.parse().unwrap()), "{bom}");
        }
        let u = |t: &str| pode(&Url::parse(t).unwrap());
        assert!(u("https://exemplo.com.br/a") && !u("ftp://exemplo.com/"));
        // Outras formas de escrever 127.0.0.1.
        assert!(!u("http://2130706433/") && !u("http://0x7f.1/") && !u("http://[::1]:80/"));
    }

    #[tokio::test]
    async fn nome_que_aponta_para_casa_e_recusado() {
        let c = cliente(Client::builder()).unwrap();
        let e = c.get("http://localhost:9/").send().await.unwrap_err();
        assert!(recusou(&e), "{e:?}");
    }
}
