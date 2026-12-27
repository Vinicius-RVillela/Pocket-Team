import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'bluetooth.dart';
import 'camera.dart';
import 'ligacao.dart';

void avisar(BuildContext context, String texto) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));

List<Map<String, dynamic>> lista(dynamic v) =>
    (v as List? ?? []).cast<Map<String, dynamic>>();

String dolar(dynamic v) => 'US\$ ${((v as num?) ?? 0).toStringAsFixed(2)}';

const _verbos = {
  'Read': 'lendo',
  'Write': 'escrevendo',
  'Edit': 'mudando',
  'NotebookEdit': 'mudando',
  'Bash': 'rodando',
  'WebFetch': 'abrindo',
  'WebSearch': 'procurando',
  'abrir_site': 'abrindo',
  'clicar': 'clicando em',
  'digitar': 'digitando em',
  'consultar_planilha': 'consultando',
  'ler_material': 'lendo',
};

/// Do caminho de um arquivo, só o nome: o resto não cabe na tela.
String curto(dynamic alvo) {
  final t = '$alvo';
  return t.startsWith('/') && !t.contains(' ') ? t.split('/').last : t;
}

/// Pergunta de novo a cada poucos segundos enquanto a tela está à vista.
mixin Atualiza<T extends StatefulWidget> on State<T> {
  Timer? _relogio;
  bool _indo = false;
  String erro = '';
  int codigo = 0;

  Future<void> buscar();

  Future<void> atualizar() async {
    if (_indo) return;
    _indo = true;
    try {
      await buscar();
      erro = '';
      codigo = 0;
    } on Falha catch (f) {
      erro = f.texto;
      codigo = f.codigo;
    } finally {
      _indo = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    atualizar();
    _relogio = Timer.periodic(const Duration(seconds: 4), (_) {
      final estado = WidgetsBinding.instance.lifecycleState;
      final aVista = ModalRoute.of(context)?.isCurrent ?? true;
      if (aVista && (estado == null || estado == AppLifecycleState.resumed)) {
        atualizar();
      }
    });
  }

  @override
  void dispose() {
    _relogio?.cancel();
    super.dispose();
  }

  Widget faixaDeErro() => erro.isEmpty
      ? const SizedBox.shrink()
      : MaterialBanner(content: Text(erro), actions: [
          TextButton(onPressed: atualizar, child: const Text('Tentar'))
        ]);
}

class Sala extends StatefulWidget {
  const Sala({super.key, required this.computador, required this.esquecer});
  final Computador computador;
  final Future<void> Function() esquecer;

  @override
  State<Sala> createState() => _Sala();
}

class _Sala extends State<Sala> with Atualiza {
  List<Map<String, dynamic>> _salas = [];
  int? _sala;
  int _aba = 0;

  @override
  Future<void> buscar() async {
    _salas = lista(await widget.computador.pedir('GET', '/v1/projetos'));
    if (!_salas.any((s) => s['id'] == _sala)) {
      _sala = _salas.isEmpty ? null : _salas.first['id'] as int;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.computador;
    final sala = _sala;
    final chave = ValueKey(sala);
    return Scaffold(
      appBar: AppBar(
        title: sala == null
            ? const Text('Pocket Team')
            : DropdownButton<int>(
                value: sala,
                underline: const SizedBox.shrink(),
                isExpanded: true,
                items: [
                  for (final s in _salas)
                    DropdownMenuItem(
                        value: s['id'] as int, child: Text('${s['nome']}'))
                ],
                onChanged: (v) => setState(() => _sala = v)),
      ),
      body: Column(children: [
        // Com salas na tela, cada aba já mostra o próprio aviso.
        if (_salas.isEmpty && codigo != 401) faixaDeErro(),
        Expanded(
          child: codigo == 401
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(30),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'Este celular foi retirado no computador, ou o pareamento não vale mais.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                            onPressed: widget.esquecer,
                            child: const Text('Parear de novo')),
                      ])))
              : _aba == 3
              ? Ajustes(computador: c, esquecer: widget.esquecer)
              : sala == null
                  ? const Center(child: Text('Nenhuma sala ainda.'))
                  : switch (_aba) {
                      0 => Equipe(
                          key: chave,
                          computador: c,
                          sala: sala,
                          privada: _salas.any(
                              (s) => s['id'] == sala && s['privado'] == true)),
                      1 => Arquivos(key: chave, computador: c, sala: sala),
                      _ => Gasto(key: chave, computador: c, sala: sala),
                    },
        ),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _aba,
        onDestinationSelected: (i) => setState(() => _aba = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.groups), label: 'Equipe'),
          NavigationDestination(icon: Icon(Icons.description), label: 'Arquivos'),
          NavigationDestination(icon: Icon(Icons.payments), label: 'Gasto'),
          NavigationDestination(icon: Icon(Icons.settings), label: 'Ajustes'),
        ],
      ),
    );
  }
}

class Equipe extends StatefulWidget {
  const Equipe(
      {super.key,
      required this.computador,
      required this.sala,
      required this.privada});
  final Computador computador;
  final int sala;
  final bool privada;

  @override
  State<Equipe> createState() => _Equipe();
}

class _Equipe extends State<Equipe> with Atualiza {
  List<Map<String, dynamic>> _agentes = [], _fila = [], _acoes = [];
  int _esperando = 0;

  @override
  Future<void> buscar() async {
    final c = widget.computador;
    final s = widget.sala;
    _agentes = lista(await c.pedir('GET', '/v1/projetos/$s/agentes'));
    _fila = lista((await c.pedir('GET', '/v1/fila') as Map)['execucoes']);
    _acoes = lista(await c.pedir('GET', '/v1/projetos/$s/acoes'));
    _esperando = (await c.pedir('GET', '/v1/aprovacoes') as List).length;
  }

  (String, bool) _situacao(Map<String, dynamic> a) {
    final meus = _fila.where((x) => x['agente_id'] == a['id']).toList();
    if (meus.isEmpty) return ('Livre', false);
    if (!meus.any((x) => x['estado'] == 'rodando')) return ('Na fila', false);
    final ultima = _acoes.where((x) => x['agente'] == a['nome']).firstOrNull;
    if (ultima == null) return ('Trabalhando', true);
    final verbo = _verbos[ultima['ferramenta']] ?? ultima['ferramenta'];
    return ('Trabalhando: $verbo ${curto(ultima['alvo'])}', true);
  }

  Future<void> _pedirAEquipe() async {
    final ok = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) =>
                Missao(computador: widget.computador, sala: widget.sala)));
    if (ok == true && mounted) {
      avisar(context, 'Pedido entregue à equipe.');
      atualizar();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
            onPressed: _pedirAEquipe,
            icon: const Icon(Icons.send),
            label: const Text('Pedir à equipe')),
        body: ListView(padding: const EdgeInsets.only(bottom: 90), children: [
          faixaDeErro(),
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => TelaCamera(computador: widget.computador))),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                  icon: const Icon(Icons.videocam),
                  label: const Text('Câmera: ver a equipe ao vivo'))),
          if (_esperando > 0)
            const ListTile(
                leading: Icon(Icons.warning_amber, color: Colors.orange),
                title: Text('Há um pedido de permissão esperando no computador.')),
          for (final a in _agentes)
            Builder(builder: (context) {
              final (texto, rodando) = _situacao(a);
              return ListTile(
                leading: CircleAvatar(
                    backgroundColor: rodando ? Colors.green : null,
                    child: Text('${a['nome']}'.characters.first)),
                title: Text('${a['nome']}  ·  ${nomeDoModelo(a['modelo'])}'),
                subtitle:
                    Text(texto, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                        builder: (_) => Agente(
                            computador: widget.computador,
                            sala: widget.sala,
                            privada: widget.privada,
                            agente: a))),
              );
            }),
        ]),
      );
}

String nomeDoModelo(dynamic id) {
  final s = '$id';
  if (s.startsWith('openrouter:')) {
    return s.substring(11).split('/').last.replaceAll(':free', ' (grátis)');
  }
  return const {'opus': 'Opus', 'sonnet': 'Sonnet', 'haiku': 'Haiku', 'auto': 'Automático'}[s] ??
      s;
}

/// Os arquivos escolhidos no celular, até irem com o pedido.
class Anexos {
  final arquivos = <PlatformFile>[];

  Future<void> escolher(BuildContext context) async {
    for (final f in await FilePicker.pickFiles()) {
      final tamanho = await f.length() ?? 0;
      if (!context.mounted) return;
      if (tamanho > 25 * 1024 * 1024) {
        avisar(context, '${f.name} passa de 25 MB.');
      } else {
        arquivos.add(f);
      }
    }
  }

  /// Sobe cada um para o material da sala e devolve a frase que vai junto do pedido.
  /// O que já subiu sai da lista, para uma nova tentativa não repetir.
  final _subidos = <PlatformFile, int>{};

  Future<String> mandar(Computador c, int sala) async {
    if (arquivos.isEmpty) return '';
    for (final f in arquivos) {
      if (_subidos.containsKey(f)) continue;
      final m = await c.pedir(
          'POST', '/c/anexo/$sala?nome=${Uri.encodeQueryComponent(f.name)}',
          bytes: await f.readAsBytes()) as Map;
      _subidos[f] = m['id'] as int;
    }
    // O computador lê os arquivos antes de o agente poder usá-los.
    for (var i = 0; i < 45; i++) {
      final todos = lista(await c.pedir('GET', '/v1/projetos/$sala/materiais'));
      final meus = todos.where((m) => _subidos.containsValue(m['id']));
      final ruim = meus.where((m) => m['estado'] == 'erro').firstOrNull;
      if (ruim != null) {
        _subidos.removeWhere((_, id) => id == ruim['id']);
        throw Falha('${ruim['titulo']}: ${ruim['aviso']}');
      }
      if (!meus.any((m) => m['estado'] == 'lendo')) {
        return '\n\nAnexei aos materiais da sala: ${arquivos.map((f) => f.name).join(", ")}';
      }
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    throw Falha('O computador ainda está lendo os anexos. Tente enviar de novo daqui a pouco.');
  }

  void limpar() {
    arquivos.clear();
    _subidos.clear();
  }
}

/// A caixa de escrever, com o clipe. Sem áudio.
class Caixa extends StatefulWidget {
  const Caixa(
      {super.key,
      required this.computador,
      required this.sala,
      required this.dica,
      required this.enviar});
  final Computador computador;
  final int sala;
  final String dica;
  final Future<void> Function(String texto) enviar;

  @override
  State<Caixa> createState() => _Caixa();
}

class _Caixa extends State<Caixa> {
  final _texto = TextEditingController();
  final _anexos = Anexos();
  bool _indo = false;

  Future<void> _enviar() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty) return;
    setState(() => _indo = true);
    try {
      final junto = await _anexos.mandar(widget.computador, widget.sala);
      await widget.enviar(texto + junto);
      _texto.clear();
      _anexos.limpar();
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    } on FileSystemException {
      if (mounted) avisar(context, 'Não consegui ler o arquivo no celular.');
    } finally {
      if (mounted) setState(() => _indo = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_anexos.arquivos.isNotEmpty)
              Wrap(spacing: 6, children: [
                for (final f in _anexos.arquivos)
                  InputChip(
                      label: Text(f.name),
                      onDeleted: () =>
                          setState(() => _anexos.arquivos.remove(f)))
              ]),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              IconButton(
                  tooltip: 'Anexar',
                  icon: const Icon(Icons.attach_file),
                  onPressed: _indo
                      ? null
                      : () async {
                          await _anexos.escolher(context);
                          if (mounted) setState(() {});
                        }),
              Expanded(
                  child: TextField(
                      controller: _texto,
                      minLines: 1,
                      maxLines: 6,
                      decoration: InputDecoration(
                          hintText: widget.dica,
                          border: const OutlineInputBorder()))),
              IconButton.filled(
                  tooltip: 'Enviar',
                  icon: _indo
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                  onPressed: _indo ? null : _enviar),
            ]),
          ]),
        ),
      );
}

class Missao extends StatelessWidget {
  const Missao({super.key, required this.computador, required this.sala});
  final Computador computador;
  final int sala;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pedir à equipe')),
        body: Column(children: [
          const Expanded(
              child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                      'O coordenador divide o pedido entre os agentes. Uma missão gasta mais do que um recado para um só.'))),
          Caixa(
              computador: computador,
              sala: sala,
              dica: 'O que a equipe deve fazer?',
              enviar: (t) async {
                await computador.pedir('POST', '/v1/projetos/$sala/missoes',
                    corpo: {'pedido': t});
                if (context.mounted) Navigator.pop(context, true);
              }),
        ]),
      );
}

/// Um boneco: a conversa, o que está fazendo, e trocar o modelo dele.
class Agente extends StatefulWidget {
  const Agente(
      {super.key,
      required this.computador,
      required this.sala,
      required this.agente,
      required this.privada});
  final Computador computador;
  final int sala;
  final bool privada;
  final Map<String, dynamic> agente;

  @override
  State<Agente> createState() => _Agente();
}

class _Agente extends State<Agente> with Atualiza {
  late Map<String, dynamic> _agente = widget.agente;
  List<Map<String, dynamic>> _mensagens = [], _fila = [];
  int? _sessao;

  @override
  Future<void> buscar() async {
    final c = widget.computador;
    final sessoes =
        lista(await c.pedir('GET', '/v1/projetos/${widget.sala}/sessoes'))
            .where((s) =>
                s['agente_id'] == _agente['id'] &&
                s['origem'] == 'app' &&
                s['missao_id'] == null)
            .toList()
          ..sort((a, b) =>
              '${b['atualizado_em']}'.compareTo('${a['atualizado_em']}'));
    _sessao = sessoes.firstOrNull?['id'] as int?;
    _mensagens = _sessao == null
        ? []
        : lista(await c.pedir('GET', '/v1/sessoes/$_sessao/mensagens'));
    _fila = lista((await c.pedir('GET', '/v1/fila') as Map)['execucoes'])
        .where((x) => x['agente_id'] == _agente['id'])
        .toList();
  }

  Future<void> _enviar(String texto) async {
    final c = widget.computador;
    _sessao ??= (await c
        .pedir('POST', '/v1/projetos/${widget.sala}/sessoes', corpo: {
      'titulo': 'Conversa com ${_agente['nome']}',
      'agente_id': _agente['id']
    }) as Map)['id'] as int;
    await c.pedir('POST', '/v1/sessoes/$_sessao/mensagens',
        corpo: {'texto': texto});
    atualizar();
  }

  Future<void> _mudar(Map<String, Object> campos) async {
    try {
      _agente = await widget.computador
          .pedir('PATCH', '/v1/agentes/${_agente['id']}', corpo: campos) as Map<String, dynamic>;
      if (mounted) setState(() {});
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    }
  }

  Future<void> _trocarModelo() async {
    try {
      final m = await widget.computador.pedir('GET', '/v1/modelos') as Map;
      if (!mounted) return;
      final ids = [
        ...(m['claude'] as List).cast<String>(),
        if (!widget.privada)
          for (final g in lista(m['gratuitos'])) g['id'] as String,
      ];
      final escolha = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (x) => ListView(children: [
                for (final id in ids)
                  ListTile(
                      title: Text(nomeDoModelo(id)),
                      selected: id == _agente['modelo'],
                      onTap: () => Navigator.pop(x, id))
              ]));
      if (escolha != null) await _mudar({'modelo': escolha});
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    }
  }

  Future<void> _renomear() async {
    final nome = TextEditingController(text: '${_agente['nome']}');
    final papel = TextEditingController(text: '${_agente['papel']}');
    final ok = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
              title: const Text('Mudar o agente'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: nome,
                    decoration: const InputDecoration(labelText: 'Nome')),
                TextField(
                    controller: papel,
                    decoration: const InputDecoration(labelText: 'Profissão')),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(x, false),
                    child: const Text('Cancelar')),
                FilledButton(
                    onPressed: () => Navigator.pop(x, true),
                    child: const Text('Salvar')),
              ],
            ));
    if (ok == true) {
      await _mudar({'nome': nome.text.trim(), 'papel': papel.text.trim()});
    }
  }

  Future<void> _parar() async {
    try {
      for (final x in _fila) {
        await widget.computador.pedir('POST', '/v1/execucoes/${x['id']}/parar');
      }
      atualizar();
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('${_agente['nome']}'), actions: [
          if (_fila.isNotEmpty)
            IconButton(
                tooltip: 'Parar',
                icon: const Icon(Icons.stop_circle),
                onPressed: _parar),
          TextButton(
              onPressed: _trocarModelo,
              child: Text(nomeDoModelo(_agente['modelo']))),
          IconButton(
              tooltip: 'Mudar nome e profissão',
              icon: const Icon(Icons.edit),
              onPressed: _renomear),
        ]),
        body: Column(children: [
          faixaDeErro(),
          Expanded(
            child: ListView(reverse: true, padding: const EdgeInsets.all(10), children: [
              if (_fila.isNotEmpty) const LinearProgressIndicator(),
              for (final m in _mensagens.reversed)
                Align(
                  alignment: m['autor'] == 'usuario'
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Card(
                    color: m['autor'] == 'usuario'
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: SelectableText('${m['texto']}')),
                  ),
                ),
            ]),
          ),
          Caixa(
              computador: widget.computador,
              sala: widget.sala,
              dica: 'Fale com ${_agente['nome']}',
              enviar: _enviar),
        ]),
      );
}

class Arquivos extends StatefulWidget {
  const Arquivos({super.key, required this.computador, required this.sala});
  final Computador computador;
  final int sala;

  @override
  State<Arquivos> createState() => _Arquivos();
}

class _Arquivos extends State<Arquivos> with Atualiza {
  List<Map<String, dynamic>> _mudancas = [], _acoes = [];

  @override
  Future<void> buscar() async {
    final c = widget.computador;
    _mudancas =
        lista(await c.pedir('GET', '/v1/projetos/${widget.sala}/mudancas'));
    _acoes = lista(await c.pedir('GET', '/v1/projetos/${widget.sala}/acoes'));
  }

  @override
  Widget build(BuildContext context) => ListView(children: [
        faixaDeErro(),
        const ListTile(
            title: Text('Arquivos mudados',
                style: TextStyle(fontWeight: FontWeight.bold))),
        if (_mudancas.isEmpty)
          const ListTile(title: Text('Nenhum arquivo mudado ainda.')),
        for (final m in _mudancas)
          ListTile(
            leading: Icon(m['novo'] == true ? Icons.note_add : Icons.edit_note),
            title: Text('${m['caminho']}'.split('/').last),
            subtitle: Text(
                '${m['agente'] ?? "Agente"}  ·  +${m['mais']} −${m['menos']}${m['desfeita'] == true ? "  ·  desfeita" : ""}\n${m['caminho']}',
                maxLines: 3,
                overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                    builder: (_) => Diferenca(
                        computador: widget.computador, id: m['id'] as int))),
          ),
        const ListTile(
            title: Text('O que mexeram por último',
                style: TextStyle(fontWeight: FontWeight.bold))),
        for (final a in _acoes.take(30))
          ListTile(
              dense: true,
              title: Text(
                  '${a['agente']} ${_verbos[a['ferramenta']] ?? a['ferramenta']} ${curto(a['alvo'])}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis)),
      ]);
}

class Diferenca extends StatelessWidget {
  const Diferenca({super.key, required this.computador, required this.id});
  final Computador computador;
  final int id;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('O que mudou')),
        body: FutureBuilder(
          future: computador.pedir('GET', '/v1/mudancas/$id'),
          builder: (context, r) {
            if (r.hasError) return Center(child: Text('${r.error}'));
            if (!r.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final linhas = (r.data as Map)['linhas'] as List?;
            if (linhas == null) {
              return const Center(
                  child: Text('Este arquivo não dá para mostrar aqui.'));
            }
            return ListView.builder(
                itemCount: linhas.length,
                itemBuilder: (context, i) {
                  final sinal = linhas[i][0] as String;
                  return Container(
                    color: sinal == '+'
                        ? Colors.green.withValues(alpha: 0.18)
                        : sinal == '-'
                            ? Colors.red.withValues(alpha: 0.18)
                            : null,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('$sinal ${linhas[i][1]}',
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 12)),
                  );
                });
          },
        ),
      );
}

class Gasto extends StatefulWidget {
  const Gasto({super.key, required this.computador, required this.sala});
  final Computador computador;
  final int sala;

  @override
  State<Gasto> createState() => _Gasto();
}

class _Gasto extends State<Gasto> with Atualiza {
  Map<String, dynamic> _uso = {};

  @override
  Future<void> buscar() async {
    _uso = await widget.computador.pedir('GET', '/v1/uso') as Map<String, dynamic>;
  }

  @override
  Widget build(BuildContext context) {
    final sala = lista(_uso['salas'])
        .where((s) => s['id'] == widget.sala)
        .firstOrNull;
    final agentes = lista(_uso['agentes'])
        .where((a) => a['projeto_id'] == widget.sala)
        .toList();
    final janelas = (_uso['limites'] as Map?)?['unifiedWindows'] as Map?;
    return ListView(children: [
      faixaDeErro(),
      for (final (chave, nome) in const [
        ('five_hour', 'Limite de 5 horas'),
        ('seven_day', 'Limite da semana')
      ])
        if ((janelas?[chave] as Map?)?['utilization'] case final num u)
          ListTile(
              title: Text('$nome: ${(u * 100).round()}%'),
              subtitle: LinearProgressIndicator(value: u.toDouble())),
      if (sala != null)
        ListTile(
            title: Text('Gasto desta sala: ${dolar(sala['gasto_usd'])}'),
            subtitle: const Text(
                'Estimativa. No plano não é cobrado à parte; serve para comparar.')),
      const ListTile(
          title: Text('Por agente, nos últimos 7 dias',
              style: TextStyle(fontWeight: FontWeight.bold))),
      for (final a in agentes)
        ListTile(
            title: Text('${a['nome']}  ·  ${nomeDoModelo(a['modelo'])}'),
            subtitle: Text(
                '${a['pedidos']} ${a['pedidos'] == 1 ? "pedido" : "pedidos"}, ${a['tokens']} tokens'),
            trailing: Text(dolar(a['custo_usd']))),
    ]);
  }
}

class Ajustes extends StatefulWidget {
  const Ajustes({super.key, required this.computador, required this.esquecer});
  final Computador computador;
  final Future<void> Function() esquecer;

  @override
  State<Ajustes> createState() => _Ajustes();
}

class _Ajustes extends State<Ajustes> with Atualiza {
  Map<String, dynamic> _a = {};

  @override
  Future<void> buscar() async {
    _a = await widget.computador.pedir('GET', '/v1/ajustes') as Map<String, dynamic>;
  }

  Future<void> _mudar(String campo, Object valor) async {
    try {
      _a = await widget.computador
          .pedir('PATCH', '/v1/ajustes', corpo: {campo: valor}) as Map<String, dynamic>;
      if (mounted) setState(() {});
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    }
  }

  Widget _chave(String campo, String titulo) => SwitchListTile(
      title: Text(titulo),
      value: _a[campo] == true,
      onChanged: (v) => _mudar(campo, v));

  Widget _numero(String campo, String titulo, int de, int ate) {
    final v = (_a[campo] as num?)?.toInt() ?? de;
    return ListTile(
      title: Text(titulo),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: 'Menos',
            icon: const Icon(Icons.remove),
            onPressed: v > de ? () => _mudar(campo, v - 1) : null),
        Text('$v'),
        IconButton(
            tooltip: 'Mais',
            icon: const Icon(Icons.add),
            onPressed: v < ate ? () => _mudar(campo, v + 1) : null),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(children: [
        faixaDeErro(),
        if (_a.isNotEmpty) ...[
          _numero('paralelos', 'Agentes ao mesmo tempo, somando as salas', 1, 6),
          _numero('simultaneos', 'Agentes ao mesmo tempo, por sala', 1, 3),
          _numero('turnos_max', 'Turnos por pedido', 1, 100),
          _chave('economico', 'Modo econômico perto do limite'),
          _chave('plano_b', 'Modelo grátis quando o limite acabar'),
          _chave('avisos', 'Avisos na área de trabalho do computador'),
        ],
        const Divider(),
        ListTile(
          leading: const Icon(Icons.bluetooth),
          title: const Text('Testar o Bluetooth'),
          onTap: () => abrirBluetooth(context),
        ),
        ListTile(
          leading: const Icon(Icons.link_off),
          title: const Text('Desparear este celular'),
          subtitle: const Text('Tire também no computador, em Ferramentas → Celular.'),
          onTap: widget.esquecer,
        ),
      ]);
}
