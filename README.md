# Pocket Team

![Versão 1.11.1](https://img.shields.io/badge/vers%C3%A3o-1.11.1-2E7D32)
![Rust](https://img.shields.io/badge/Rust-motor-000000)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF)
![Flutter 3.47](https://img.shields.io/badge/Flutter-3.47-02569B)
![Linux](https://img.shields.io/badge/Linux-Arch%20%7C%20Debian%20%7C%20Mint-1793D1)
[![Licença Apache 2.0](https://img.shields.io/badge/licen%C3%A7a-Apache%202.0-blue)](LICENSE)

**Uma equipe de agentes de IA que trabalha numa sala 3D, no seu computador.** Você pede em
português, os agentes dividem o serviço, e dá para ver cada um andando, sentando à mesa e
trabalhando, no notebook ou pelo celular.

*Read in English: [README.en.md](README.en.md).*

<p align="center">
  <img src="docs/imagens/sala.png" alt="A sala do Pocket Team, com os agentes e a prévia da mini câmera" width="900">
</p>

> As imagens usam dados de teste, geradas pelos roteiros do próprio projeto.

## Sumário

- [Como este projeto foi feito](#como-este-projeto-foi-feito)
- [O que o projeto mostra](#o-que-o-projeto-mostra)
- [O que ele faz](#o-que-ele-faz)
- [Linguagens e tecnologias](#linguagens-e-tecnologias)
- [Como funciona](#como-funciona)
- [Decisões técnicas](#decisões-técnicas)
- [Como rodar](#como-rodar)
- [Testes](#testes)
- [Estrutura](#estrutura)
- [Roadmap](#roadmap)
- [Créditos de arte](#créditos-de-arte)
- [Autor](#autor)
- [Licença](#licença)

## Como este projeto foi feito

**O Pocket Team foi programado inteiramente por inteligência artificial**
([Claude Code](https://claude.com/claude-code), da Anthropic), para poupar tempo.
**Quem dirige é uma pessoa:** o que fazer, por que fazer e como deve funcionar foram decisões
minhas, assim como as prioridades, os testes no meu notebook e no meu celular e a aprovação
de cada entrega.

A intenção é ter um jeito visual e fácil de usar agentes de IA: em vez de um terminal cheio de
texto, uma sala em que se vê quem está fazendo o quê, quanto está gastando e quando precisa de
permissão. Também é um projeto de estudo, para eu aprender como um programa desse tamanho se
organiza.

## O que o projeto mostra

Para quem quer conferir no código:

| Tema | O que foi feito | Onde ver |
|---|---|---|
| **Segurança local** | O motor atende só neste computador, com token novo a cada abertura | `backend/src/main.rs`, `backend/src/api.rs` |
| **Acesso pelo celular** | HTTPS com certificado fixado, pareamento por código de uma vez e lista fechada do que dá para pedir | `backend/src/celular.rs` |
| **Vídeo ao vivo** | Só o quadro mais novo fica na memória; quem atrasa pula para ele, e quem some da rede deixa de contar | `backend/src/camera.rs` |
| **Testes** | Mais de 220 testes do motor, com um Claude simulado, e roteiros que dirigem a janela | `backend/tests/`, `godot/testes/` |

## O que ele faz

| Área | O que tem |
|---|---|
| **Equipe** | Agentes com nome, profissão e roupa; missões em que um coordenador divide o pedido; reuniões, debates e revisão |
| **IAs** | Claude Code da sua conta, modelos gratuitos na nuvem (com troca automática no limite) e, se quiser, ChatGPT, Gemini, Grok e Muse |
| **Controle** | Pedido de permissão antes de ação perigosa, gasto por agente, desfazer mudanças em arquivos, botão "Parar tudo" |
| **Sala 3D** | Móveis, paredes e andar de cima editáveis, dia e noite, clima, bicho de estimação, café e jogos para a pausa |
| **Mini câmera** | Filma a sala a 25 quadros por segundo; no celular, mostra cada agente com o nome e a tarefa |
| **Celular (Android)** | Pelo Wi-Fi: equipe, arquivos mudados, gasto, pedidos com anexo, ajustes e a câmera ao vivo |
| **Ferramentas** | Planilhas e PDF, busca, transcrição de áudio e vídeo, memória em cofre do Obsidian, pedidos pelo WhatsApp Web |

A lista completa, do mais novo para o mais antigo, está no [CHANGELOG](CHANGELOG.md).

| | |
|---|---|
| ![Menu](docs/imagens/menu.png) | ![Imagem da mini câmera](docs/imagens/mini-camera.png) |
| **Menu:** salas, cofres e gráficos | **Mini câmera:** o que o celular vê |

## Linguagens e tecnologias

| Parte | Linguagem | Tamanho aproximado | Pasta |
|---|---|---|---|
| Motor: fila de tarefas, agentes, permissões, banco | **Rust** (axum, tokio, SQLite) | 40 mil linhas | `backend/` |
| Janela e sala 3D | **GDScript** (Godot 4.8) e shaders | 26 mil linhas | `godot/` |
| Aplicativo de celular | **Dart** (Flutter) e um pouco de **Kotlin** | 2 mil linhas | `celular/` |
| Modelos 3D e sons, gerados por código | **Python** (Blender) | | `godot/modelos/` |
| Instalação e testes | Shell e Python | | `*.sh`, `godot/testes/` |

## Como funciona

```
Janela (Godot) ──HTTP e WebSocket, só neste computador──▶ Motor (Rust) ──▶ SQLite
                                                              │
                                  Claude Code, modelos gratuitos e outras IAs
                                                              │
Celular (Flutter) ──HTTPS pelo Wi-Fi, certificado fixado──────┘
```

1. A janela abre o motor, que atende só em `127.0.0.1` com um token novo a cada vez.
2. Um pedido vira tarefas numa fila. Cada agente é uma execução do Claude Code (ou de outra IA)
   na pasta da sala.
3. O motor avisa a janela do que cada um está fazendo, e o boneco faz o mesmo na sala.
4. A mini câmera só filma enquanto alguém assiste. A janela manda os quadros ao motor, que
   guarda só o mais novo e repassa ao celular. Nada é gravado.

## Decisões técnicas

- **Motor separado da janela.** As regras, a fila e o banco ficam no motor em Rust; a janela em
  Godot só mostra e pede. Assim o motor é testado sem abrir tela nenhuma.
- **O celular não tem a mesma porta da janela.** É outro servidor, desligado de fábrica, em que
  só existe o que está na lista. Contas, cofres e permissões ficam só no computador.
- **A câmera filma a sala, não a tela.** É uma segunda câmera dentro da sala 3D: conversas,
  menus e outros programas nunca entram no vídeo.
- **Filmar só quando alguém vê.** Sem espectador, o custo é zero; com espectador, a janela roda
  a 50 quadros e a câmera pega um sim, um não, para dar 25 certos.

## Como rodar

Em qualquer dos sistemas, os agentes precisam do [Claude Code](https://claude.com/claude-code) instalado e com
a sua conta conectada. Computadores de 64 bits (x86_64).

### Debian 13, Linux Mint 27 e Ubuntu 26.04

```bash
sudo apt install git
git clone https://github.com/Vinicius-RVillela/Pocket-Team.git
cd Pocket-Team
./instalar-debian.sh
```

O instalador mostra os pacotes que faltam e pergunta antes de instalar, baixa o Godot 4.8 oficial
(conferindo a soma) e o programa já compilado da [última versão](https://github.com/Vinicius-RVillela/Pocket-Team/releases),
e põe o Pocket Team no menu. Rode como o seu usuário, sem `sudo` na frente.

Se o seu usuário do Debian não tem `sudo`, instale antes, como administrador (`su -`), os pacotes
que o instalador lista, e rode o instalador de novo como o seu usuário.

**O que foi testado e o que não foi:** instalação do zero e abertura da janela no Debian 13 e no
Ubuntu 26.04 (a base do Mint 27), em sistemas isolados, com tela virtual e placa de vídeo AMD.
Ainda não foi testado num computador com o Mint instalado, com placa NVIDIA ou Intel, com som ou
com o login do Claude. O isolamento (bubblewrap) também não foi testado sob o AppArmor do Ubuntu
e do Mint; o instalador confere e avisa se ele não funcionar.
Versões anteriores (Mint 22, Debian 12) não são atendidas. O Firefox controlado pelos agentes
precisa do [geckodriver](https://github.com/mozilla/geckodriver/releases), que não vem no `apt`;
no Debian, a voz também precisa do [whisper.cpp](https://github.com/ggml-org/whisper.cpp).

### Arch Linux

Onde o programa é desenvolvido (KDE Plasma, Wayland). Precisa do [Godot 4.8](https://godotengine.org)
e do [Rust](https://rustup.rs); `qrencode` e Flutter são opcionais.

```bash
git clone https://github.com/Vinicius-RVillela/Pocket-Team.git
cd Pocket-Team
(cd backend && cargo build --release --target-dir target/final)
./godot/abrir.sh
```

**Celular:** compile com `flutter build apk --release` em `celular/`, instale no Android 14 ou
mais novo, e no computador abra *Ferramentas > Celular* para parear.

## Testes

```bash
cd backend && cargo test --release --target-dir target/final   # motor, com um Claude simulado
cd godot && ./testar.sh filmagem                               # um roteiro da janela
cd celular && flutter test
```

Os testes usam pastas temporárias e IAs de mentira: não gastam dinheiro nem tocam nos seus dados.

## Estrutura

```
backend/    motor em Rust (src) e testes (tests)
godot/      janela e sala 3D: nucleo (dados), janela (telas), sala (3D), testes
celular/    aplicativo Android em Flutter
docs/       imagens deste README
*.sh        abrir, empacotar e instalar (instalar-debian.sh para Debian e Mint)
```

## Roadmap

- A câmera no celular ainda não foi testada em aparelho; os 25 quadros por segundo foram
  medidos no computador, com um celular simulado.
- O celular funciona pelo Wi-Fi; por Bluetooth só há um teste de ida e volta.
- A versão para Windows ainda não está neste repositório.
- Integração contínua (GitHub Actions).

## Créditos de arte

Bonecos, móveis, animações e sons são gerados pelo próprio projeto. Os modelos de terceiros
publicados aqui são CC0 (Kay Lousberg, Kenney e outros), listados em
[godot/CREDITOS.md](godot/CREDITOS.md).

## Autor

**Vinícius Ribeiro Villela**, estudante de Ciências da Computação no Centro Universitário
Fundação de Ensino Octávio Bastos, em São João da Boa Vista (SP); começo o 2º período em 2027.

- LinkedIn: [vinicius-ribeiro-villela](https://www.linkedin.com/in/vinicius-ribeiro-villela-b2364341a/)
- GitHub: [@Vinicius-RVillela](https://github.com/Vinicius-RVillela)

Dúvidas, sugestões e críticas são bem-vindas nas
[issues](https://github.com/Vinicius-RVillela/Pocket-Team/issues).

## Licença

Distribuído sob a [Licença Apache 2.0](LICENSE). Quem redistribuir este software, modificado
ou não, deve manter o aviso do arquivo [NOTICE](NOTICE), com o nome do autor.
