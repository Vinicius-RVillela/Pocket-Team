import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'bluetooth.dart';
import 'ligacao.dart';
import 'telas.dart';

const _cofre = FlutterSecureStorage();
const _canal = MethodChannel('pocketteam/link');
const roxo = Color(0xff5b3fc4);

void main() => runApp(const Aplicativo());

class Aplicativo extends StatelessWidget {
  const Aplicativo({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Pocket Team',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: roxo, useMaterial3: true),
        darkTheme: ThemeData(
            colorSchemeSeed: roxo,
            brightness: Brightness.dark,
            useMaterial3: true),
        home: const Raiz(),
      );
}

/// Sem computador pareado, a tela de parear; com um, o programa.
class Raiz extends StatefulWidget {
  const Raiz({super.key});

  @override
  State<Raiz> createState() => _Raiz();
}

class _Raiz extends State<Raiz> {
  Computador? _computador;
  bool _lido = false;

  @override
  void initState() {
    super.initState();
    _canal.setMethodCallHandler((c) async {
      if (c.method == 'link') _abriuLink(c.arguments as String?);
    });
    _ler();
  }

  Future<void> _ler() async {
    String? guardado;
    try {
      guardado = await _cofre.read(key: 'computador');
    } on Object {
      // Guardado ilegível (aparelho restaurado): pareia de novo.
    }
    if (!mounted) return;
    setState(() {
      _computador = Computador.doGuardado(guardado);
      _lido = true;
    });
    try {
      // O Android guarda o link que abriu o app e o entrega de novo depois de uma atualização
      // ou quando fecha o app sozinho: cada link só é perguntado uma vez.
      final link = await _canal.invokeMethod<String>('inicial');
      if (link != null && link != await _cofre.read(key: 'link')) {
        // Só fica tratado se a pessoa recusou ou se o pareamento deu certo.
        if (await _abriuLink(link)) {
          await _cofre.write(key: 'link', value: link);
        }
      }
    } on MissingPluginException {
      // Nos testes não há o lado Android.
    }
  }

  /// Um link pode vir de qualquer lugar: só pareia se a pessoa confirmar o endereço.
  Future<bool> _abriuLink(String? link) async {
    final lido = link == null ? null : Computador.doLink(link);
    if (lido == null || !mounted) return false;
    final (computador, codigo) = lido;
    final sim = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Parear com este computador?'),
        content: Text(
            '${computador.enderecos.join(" ou ")}\n\nSó aceite se você acabou de ler o QR code na tela do seu computador.'
            '${_computador == null ? "" : "\n\nO computador de antes será esquecido."}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Não')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Parear')),
        ],
      ),
    );
    if (sim != true) return sim == false;
    try {
      await parear(computador, codigo);
      return true;
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
      return false;
    }
  }

  Future<void> parear(Computador c, String codigo) async {
    final r = await c.pedir('POST', '/c/parear',
        corpo: {'codigo': codigo, 'nome': 'Celular Android'});
    c.chave = (r as Map)['chave'] as String;
    await _cofre.write(key: 'computador', value: jsonEncode(c.paraGuardar()));
    if (mounted) setState(() => _computador = c);
  }

  Future<void> _esquecer() async {
    await _cofre.delete(key: 'computador');
    if (mounted) setState(() => _computador = null);
  }

  @override
  Widget build(BuildContext context) {
    if (!_lido) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final c = _computador;
    return c == null
        ? Parear(parear: parear, link: _abriuLink)
        : Sala(key: ValueKey(c.chave), computador: c, esquecer: _esquecer);
  }
}

class Parear extends StatefulWidget {
  const Parear({super.key, required this.parear, required this.link});
  final Future<void> Function(Computador, String) parear;
  final void Function(String) link;

  @override
  State<Parear> createState() => _Parear();
}

class _Parear extends State<Parear> {
  final _endereco = TextEditingController();
  final _porta = TextEditingController(text: '47800');
  final _codigo = TextEditingController();
  bool _indo = false;

  Future<void> _ir() async {
    final porta = int.tryParse(_porta.text.trim());
    if (_endereco.text.trim().isEmpty ||
        porta == null ||
        _codigo.text.trim().isEmpty) {
      avisar(context, 'Preencha o endereço, a porta e o código.');
      return;
    }
    setState(() => _indo = true);
    try {
      final c = Computador(
          enderecos: [_endereco.text.trim()], porta: porta, digital: '');
      final d = (await c.espiar()).toUpperCase();
      if (!mounted) return;
      final igual = await showDialog<bool>(
        context: context,
        builder: (x) => AlertDialog(
          title: const Text('Confira no computador'),
          content: Text(
              '${d.substring(0, 4)} ${d.substring(4, 8)} ${d.substring(8, 12)}',
              style: const TextStyle(fontSize: 26, fontFamily: 'monospace')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(x, false),
                child: const Text('Está diferente')),
            FilledButton(
                onPressed: () => Navigator.pop(x, true),
                child: const Text('É igual')),
          ],
        ),
      );
      if (igual != true) return;
      c.digital = d.toLowerCase();
      await widget.parear(c, _codigo.text.trim());
    } on Falha catch (f) {
      if (mounted) avisar(context, f.texto);
    } finally {
      if (mounted) setState(() => _indo = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pocket Team'), actions: const [
          BotaoBluetooth(),
        ]),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          const Text(
              'No computador, abra Ferramentas → Celular, ligue o acesso e toque em “Parear um celular”.\n\n'
              'Depois aponte a câmera do celular para o QR code, ou preencha abaixo.'),
          const SizedBox(height: 20),
          TextField(
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Colar o link do QR code (se a câmera só mostrar o texto)'),
              onChanged: (t) {
                final lido = Computador.doLink(t.trim());
                if (lido == null) return;
                FocusScope.of(context).unfocus();
                widget.link(t.trim());
              }),
          TextField(
              controller: _endereco,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                  labelText: 'Endereço (ex.: 192.168.0.10)')),
          TextField(
              controller: _porta,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Porta')),
          TextField(
              controller: _codigo,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Código')),
          const SizedBox(height: 20),
          FilledButton(
              onPressed: _indo ? null : _ir,
              child: Text(_indo ? 'Procurando…' : 'Parear')),
        ]),
      );
}
