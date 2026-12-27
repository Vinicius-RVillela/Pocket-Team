// Tudo o que depende do desenho do WhatsApp Web fica aqui: se ele mudar, só isto muda.
const [acao, texto] = arguments;
const principal = document.querySelector('#main');
if (!principal) {
  return { estado: document.querySelector('canvas, [data-ref]') ? 'qr' : 'abra' };
}
// Só a conversa da pessoa com ela mesma: o título termina em "(você)" e não há mensagem recebida.
const titulo = principal.querySelector('header span[dir="auto"]')?.textContent ?? '';
if (!/\((você|you|tu)\)\s*$/i.test(titulo) || principal.querySelector('.message-in')) {
  return { estado: 'outra' };
}
const caixa = principal.querySelector('footer [contenteditable="true"]');
if (acao === 'escrever') {
  // A pessoa pode estar escrevendo: não mistura.
  if (!caixa || caixa.innerText.trim()) return { estado: 'ocupada' };
  caixa.focus();
  document.execCommand('insertText', false, texto);
  return { estado: 'ok' };
}
if (acao === 'enviar') {
  const botao = principal.querySelector(
    'footer button[aria-label="Enviar"], footer button[aria-label="Send"], footer [data-icon*="send"]');
  if (!botao) return { estado: 'ocupada' };
  (botao.closest('button') ?? botao).click();
  return { estado: 'ok' };
}
return {
  estado: 'ok',
  mensagens: [...principal.querySelectorAll('[data-id]')].map((m) => ({
    id: m.getAttribute('data-id'),
    texto: m.querySelector('.selectable-text')?.innerText ?? '',
  })),
};
