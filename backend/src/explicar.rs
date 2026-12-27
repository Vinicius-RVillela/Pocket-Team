//! Diz em português o que um comando faz, antes de a pessoa permitir. É um
//! dicionário aqui dentro: nada sai do computador e nada gasta o plano. O que ele
//! não conhece, ele diz que não conhece, e nunca diz que é seguro.

/// Uma frase por parte do comando.
pub fn comando(texto: &str) -> Vec<String> {
    let mut frases = Vec::new();
    for parte in partes(texto) {
        let p = &parte.palavras;
        if p.is_empty() && parte.saidas.is_empty() {
            continue;
        }
        let mut frase = match parte.ligacao {
            Ligacao::Inicio => String::new(),
            Ligacao::Depois => "Depois, ".into(),
            Ligacao::SeDeuCerto => "Se deu certo, ".into(),
            Ligacao::SeFalhou => "Se falhou, ".into(),
            Ligacao::Recebe => "Com o resultado anterior, ".into(),
        };
        frase += &programa(p);
        for (acrescenta, alvo) in &parte.saidas {
            frase += &if *acrescenta {
                format!(" Acrescenta o resultado no fim de {alvo}.")
            } else {
                format!(" Grava o resultado em {alvo}, apagando o que havia lá.")
            };
        }
        if parte.dentro {
            frase += " Há um comando escondido dentro deste ($( ) ou crases): leia com atenção.";
        }
        let mut letras = frase.chars();
        if let Some(primeira) = letras.next() {
            frases.push(primeira.to_uppercase().chain(letras).collect());
        }
    }
    frases
}

#[derive(Clone, Copy)]
enum Ligacao {
    Inicio,
    Depois,
    SeDeuCerto,
    SeFalhou,
    Recebe,
}

struct Parte {
    ligacao: Ligacao,
    palavras: Vec<String>,
    /// (acrescenta, arquivo)
    saidas: Vec<(bool, String)>,
    dentro: bool,
}

impl Parte {
    fn nova(ligacao: Ligacao) -> Self {
        Self {
            ligacao,
            palavras: Vec::new(),
            saidas: Vec::new(),
            dentro: false,
        }
    }
}

/// Separa nas ligações do shell, respeitando aspas.
fn partes(texto: &str) -> Vec<Parte> {
    let mut l = vec![Parte::nova(Ligacao::Inicio)];
    let mut palavra = String::new();
    let mut tem = false;
    let mut aspas: Option<char> = None;
    // Depois de `>`, a próxima palavra é o arquivo.
    let mut saida: Option<bool> = None;
    let mut c = texto.chars().peekable();
    fn fechar(l: &mut [Parte], palavra: &mut String, tem: &mut bool, saida: &mut Option<bool>) {
        if !*tem {
            return;
        }
        let p = std::mem::take(palavra);
        *tem = false;
        let ultima = l.last_mut().expect("sempre há uma");
        match saida.take() {
            Some(_) if p == "/dev/null" => {}
            Some(acrescenta) => ultima.saidas.push((acrescenta, p)),
            None => ultima.palavras.push(p),
        }
    }
    while let Some(x) = c.next() {
        if let Some(a) = aspas {
            if x == a {
                aspas = None;
            } else {
                if a == '"' && (x == '`' || (x == '$' && c.peek() == Some(&'('))) {
                    l.last_mut().expect("sempre há uma").dentro = true;
                }
                palavra.push(x);
            }
            continue;
        }
        let ligacao = match x {
            '\'' | '"' => {
                aspas = Some(x);
                tem = true;
                None
            }
            '\\' => {
                if let Some(y) = c.next() {
                    palavra.push(y);
                    tem = true;
                }
                None
            }
            ' ' | '\t' => {
                fechar(&mut l, &mut palavra, &mut tem, &mut saida);
                None
            }
            '\n' | ';' => Some(Ligacao::Depois),
            '|' if c.next_if_eq(&'|').is_some() => Some(Ligacao::SeFalhou),
            '|' => Some(Ligacao::Recebe),
            '&' if c.next_if_eq(&'&').is_some() => Some(Ligacao::SeDeuCerto),
            // `2>&1` e `&>` só juntam os avisos à saída.
            '&' if c.peek() == Some(&'>') || saida.is_some() => None,
            '&' => Some(Ligacao::Depois),
            '>' => {
                if palavra.chars().all(|d| d.is_ascii_digit()) {
                    palavra.clear();
                    tem = false;
                }
                fechar(&mut l, &mut palavra, &mut tem, &mut saida);
                let acrescenta = c.next_if_eq(&'>').is_some();
                if c.next_if_eq(&'&').is_some() {
                    c.next();
                } else {
                    saida = Some(acrescenta);
                }
                None
            }
            _ => {
                if x == '`' || (x == '$' && c.peek() == Some(&'(')) {
                    l.last_mut().expect("sempre há uma").dentro = true;
                }
                palavra.push(x);
                tem = true;
                None
            }
        };
        if let Some(ligacao) = ligacao {
            fechar(&mut l, &mut palavra, &mut tem, &mut saida);
            l.push(Parte::nova(ligacao));
        }
    }
    fechar(&mut l, &mut palavra, &mut tem, &mut saida);
    l
}

fn programa(palavras: &[String]) -> String {
    let mut p: &[String] = palavras;
    // `NOME=valor` antes do programa só prepara o ambiente.
    while p
        .first()
        .is_some_and(|x| x.contains('=') && !x.starts_with('-'))
    {
        p = &p[1..];
    }
    let Some(nome) = p.first() else {
        return "prepara um valor para os próximos comandos.".into();
    };
    let nome = nome.rsplit('/').next().unwrap_or(nome);
    let resto = &p[1..];
    if nome == "xargs" {
        let pula = resto
            .iter()
            .position(|x| !x.starts_with('-'))
            .unwrap_or(resto.len());
        return format!(
            "para cada item do resultado anterior, {}",
            programa(&resto[pula..])
        );
    }
    if nome == "command" && resto.first().is_some_and(|x| !x.starts_with('-')) {
        return programa(resto);
    }
    if matches!(nome, "sudo" | "pkexec" | "doas") {
        return format!(
            "COMO ADMINISTRADOR (mexe no sistema todo): {}",
            programa(resto)
        );
    }
    if matches!(
        nome,
        "nohup" | "nice" | "time" | "env" | "setsid" | "timeout"
    ) {
        let pula = resto
            .iter()
            .position(|x| {
                !x.starts_with('-')
                    && !x.contains('=')
                    && !x.chars().next().is_some_and(|d| d.is_ascii_digit())
            })
            .unwrap_or(resto.len());
        return programa(&resto[pula..]);
    }
    let alvos: Vec<&str> = resto
        .iter()
        .filter(|x| !x.starts_with('-'))
        .map(String::as_str)
        .collect();
    let em = if alvos.is_empty() {
        String::new()
    } else {
        format!(": {}", alvos.join(", "))
    };
    let tem = |letra: char, longa: &str| {
        resto.iter().any(|x| {
            x == longa || (x.starts_with('-') && !x.starts_with("--") && x.contains(letra))
        })
    };
    let sub = alvos.first().copied().unwrap_or_default();
    match nome {
        "ls" | "tree" => format!("lista os arquivos de uma pasta{em}."),
        "cd" => format!("entra numa pasta{em}."),
        "pwd" => "mostra em que pasta está.".into(),
        "cat" | "bat" | "less" => format!("mostra o conteúdo de arquivos{em}."),
        "head" => format!("mostra o começo de um texto{em}."),
        "tail" => format!("mostra o fim de um texto{em}."),
        "grep" | "rg" => format!("procura um texto dentro de arquivos{em}."),
        "find" if resto.iter().any(|x| x == "-delete") => {
            format!("procura arquivos e APAGA os que encontrar{em}.")
        }
        "find" if resto.iter().any(|x| x == "-exec" || x == "-execdir") => {
            format!("procura arquivos e roda um comando em cada um{em}.")
        }
        "find" => format!("procura arquivos{em}."),
        "rm" => format!(
            "APAGA de vez, sem passar pela lixeira{}{em}.",
            if tem('r', "--recursive") || tem('R', "--recursive") {
                ", pastas inteiras com tudo dentro"
            } else {
                ""
            }
        ),
        "rmdir" => format!("apaga pastas vazias{em}."),
        "cp" => format!("copia (o último nome é o destino e pode ser substituído){em}."),
        "mv" => format!("move ou renomeia (o último nome é o destino e pode ser substituído){em}."),
        "mkdir" => format!("cria pastas{em}."),
        "touch" => format!("cria um arquivo vazio ou muda a data dele{em}."),
        "echo" | "printf" => "escreve um texto.".into(),
        "wc" => format!("conta linhas, palavras ou letras{em}."),
        "sort" => "põe linhas em ordem.".into(),
        "uniq" => "tira linhas repetidas.".into(),
        "sed" if tem('i', "--in-place") => format!("MUDA o texto dentro de arquivos{em}."),
        "sed" | "awk" | "cut" | "tr" | "jq" => "transforma um texto.".into(),
        "chmod" => format!("muda quem pode ler, escrever ou rodar{em}."),
        "chown" => format!("muda o dono de arquivos{em}."),
        "ln" => format!("cria um atalho{em}."),
        "tar"
            if tem('x', "--extract")
                || resto
                    .first()
                    .is_some_and(|x| !x.starts_with('-') && x.contains('x')) =>
        {
            format!("extrai um pacote compactado{em}.")
        }
        "tar" => format!("junta ou olha arquivos num pacote{em}."),
        "unzip" => format!("extrai um arquivo zip, podendo substituir outros{em}."),
        "zip" | "gzip" | "zstd" | "7z" => format!("compacta ou extrai arquivos{em}."),
        "curl" | "wget" => format!("acessa a internet; pode baixar ou ENVIAR dados{em}."),
        "git" => git(sub, &alvos),
        "npm" | "pnpm" | "yarn" | "bun" => match sub {
            "install" | "i" | "add" | "ci" => {
                "baixa e instala pacotes da internet, que podem rodar programas na instalação."
                    .into()
            }
            _ => format!("roda uma tarefa do projeto com o {nome}{em}."),
        },
        "pip" | "pipx" | "uv" if sub == "install" || alvos.contains(&"install") => {
            format!("baixa e instala pacotes de Python da internet{em}.")
        }
        "python" | "python3" | "node" | "bash" | "sh" | "zsh" => {
            format!("roda um programa; o que ele faz depende do que está escrito nele{em}.")
        }
        "cargo" => format!("compila, testa ou roda um projeto em Rust, baixando o que faltar{em}."),
        "make" => format!("roda as receitas do projeto, que podem fazer qualquer coisa{em}."),
        "kill" | "pkill" | "killall" => format!("ENCERRA programas{em}."),
        "ps" | "top" | "pgrep" => "mostra os programas abertos.".into(),
        "df" | "du" | "free" => "mostra o espaço ou a memória em uso.".into(),
        "pacman" | "yay" | "paru" => {
            if resto.iter().any(|x| x.starts_with("-R")) {
                format!("REMOVE programas do sistema{em}.")
            } else if resto
                .iter()
                .any(|x| x.starts_with("-S") && !x.starts_with("-Ss"))
            {
                format!("instala ou atualiza programas do sistema{em}.")
            } else {
                format!("consulta os programas instalados{em}.")
            }
        }
        "apt" | "apt-get" | "aptitude" => {
            let tem = |v: &[&str]| resto.iter().any(|x| v.iter().any(|y| x == y));
            if tem(&["remove", "purge", "autoremove", "autopurge"]) {
                format!("REMOVE programas do sistema{em}.")
            } else if tem(&[
                "install",
                "reinstall",
                "upgrade",
                "full-upgrade",
                "dist-upgrade",
            ]) {
                format!("instala ou atualiza programas do sistema{em}.")
            } else {
                format!("consulta os programas do sistema{em}.")
            }
        }
        "dpkg" => format!("mexe nos pacotes do sistema{em}."),
        "flatpak" => format!("mexe em programas Flatpak{em}."),
        "systemctl" => format!("liga, desliga ou consulta serviços do sistema{em}."),
        "rsync" => format!("copia ou sincroniza pastas, inclusive para outro computador{em}."),
        "ssh" | "scp" | "sftp" => format!("conecta a OUTRO computador{em}."),
        "docker" | "podman" => format!("mexe em contêineres{em}."),
        "xdg-open" => format!("abre no programa padrão{em}."),
        "ffmpeg" => "converte ou corta áudio e vídeo.".into(),
        "tee" => format!("mostra o texto e também grava em arquivos{em}."),
        "diff" | "cmp" => format!("compara arquivos{em}."),
        "stat" | "file" => format!("mostra informações de um arquivo{em}."),
        "which" | "command" => "procura onde um programa está instalado.".into(),
        "sleep" => "espera um tempo.".into(),
        "date" => "mostra a data e a hora.".into(),
        "test" | "[" | "true" | "false" => "confere uma condição.".into(),
        outro => {
            format!("não sei explicar o programa \"{outro}\". Leia o comando antes de permitir.")
        }
    }
}

fn git(sub: &str, alvos: &[&str]) -> String {
    let resto = alvos.get(1..).unwrap_or_default().join(", ");
    let em = if resto.is_empty() {
        String::new()
    } else {
        format!(": {resto}")
    };
    match sub {
        "branch" if alvos.len() > 1 => {
            format!("cria, muda ou APAGA um ramo do projeto (git){em}.")
        }
        "status" | "log" | "diff" | "show" | "branch" => {
            format!("consulta o histórico do projeto (git){em}.")
        }
        "add" => format!("separa arquivos para salvar no histórico{em}."),
        "commit" => "salva uma versão no histórico do projeto.".into(),
        "push" => "ENVIA o projeto para um servidor na internet.".into(),
        "pull" | "fetch" | "clone" => "baixa o projeto ou novidades de um servidor.".into(),
        "reset" | "clean" | "checkout" | "restore" | "rm" => {
            format!("pode DESCARTAR mudanças que ainda não foram salvas{em}.")
        }
        _ => format!("faz uma operação no histórico do projeto (git {sub})."),
    }
}

#[cfg(test)]
mod testes {
    use super::comando;

    fn um(t: &str) -> String {
        comando(t).join(" ")
    }

    #[test]
    fn explica_cada_parte() {
        let l = comando("cd /tmp/x && rm -rf velho; ls | grep a > lista.txt");
        assert_eq!(l.len(), 4, "{l:?}");
        assert!(l[1].starts_with("Se deu certo, APAGA"), "{l:?}");
        assert!(l[1].contains("pastas inteiras"));
        assert!(l[3].contains("Grava o resultado em lista.txt"));
    }

    #[test]
    fn avisa_o_que_nao_sabe_e_o_que_esta_escondido() {
        assert!(um("zzz-desconhecido -a").contains("ão sei explicar"));
        assert!(um("echo \"$(rm x)\"").contains("escondido"));
        assert!(um("sudo pacman -S vim").contains("ADMINISTRADOR"));
    }

    #[test]
    fn aspas_nao_separam() {
        assert_eq!(comando("echo 'a; b | c' 2>&1 >/dev/null").len(), 1);
        assert!(um("ls | xargs rm -rf").contains("APAGA"));
        assert!(um("command rm x").contains("APAGA"));
        assert!(um("tar xzf a.tgz").contains("xtrai"));
        assert!(um("git branch -D velho").contains("APAGA"));
    }
}
