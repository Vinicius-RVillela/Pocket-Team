# Segurança

O Pocket Team roda agentes de IA que leem e mudam arquivos do computador. Leia isto antes de usar.

## Como o programa se protege

- O motor atende só em `127.0.0.1`, com um token novo a cada abertura; pedidos com `Origin` (sites no navegador) são recusados.
- A porta do aplicativo de celular vem **desligada**. Ligada, usa HTTPS com certificado próprio fixado no app, pareamento por código de uma vez (3 minutos), uma chave por aparelho que pode ser retirada, e uma **lista fechada** do que dá para pedir.
- A mini câmera manda só a imagem da sala 3D. Nada é gravado, e o vídeo para na hora se o celular for retirado.
- Ações perigosas pedem permissão. O botão "Acesso a tudo" vem desligado.
- Sala privada nunca vai para modelo gratuito nem para outras IAs.
- O programa não pede nem guarda as senhas das suas contas de IA.

## Limites

É um projeto pessoal e de estudo, sem auditoria externa. Não exponha a porta do celular à internet:
ela foi feita para a rede de casa. Com "Acesso a tudo" ligado, os agentes têm o mesmo alcance que você.

## Relatar um problema

Abra uma [issue](https://github.com/Vinicius-RVillela/Pocket-Team/issues) pedindo contato, **sem
publicar os detalhes** que permitam abusar da falha.
