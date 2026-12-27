/// Teste de Bluetooth: mostra os aparelhos já pareados e mede uma ida e volta com o computador.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _canal = MethodChannel('pocketteam/bt');

void abrirBluetooth(BuildContext context) => Navigator.push(context,
    MaterialPageRoute<void>(builder: (_) => const TelaBluetooth()));

class BotaoBluetooth extends StatelessWidget {
  const BotaoBluetooth({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
      tooltip: 'Testar o Bluetooth',
      icon: const Icon(Icons.bluetooth),
      onPressed: () => abrirBluetooth(context));
}

class TelaBluetooth extends StatefulWidget {
  const TelaBluetooth({super.key});

  @override
  State<TelaBluetooth> createState() => _TelaBluetooth();
}

class _TelaBluetooth extends State<TelaBluetooth> {
  List<Map<Object?, Object?>> _aparelhos = [];
  String _resultado = '';
  String _escolhido = '';
  bool _indo = false;

  @override
  void initState() {
    super.initState();
    _listar();
  }

  Future<void> _fazer(Future<void> Function() passo) async {
    setState(() => _indo = true);
    try {
      await passo();
    } on PlatformException catch (e) {
      _resultado = e.message ?? e.code;
    } finally {
      if (mounted) setState(() => _indo = false);
    }
  }

  Future<void> _listar() => _fazer(() async {
        final r = await _canal.invokeListMethod<Map<Object?, Object?>>('pareados');
        _aparelhos = r ?? [];
      });

  Future<void> _testar(String endereco, String nome) => _fazer(() async {
        _escolhido = endereco;
        _resultado = 'Testando com $nome… pode levar até um minuto.';
        setState(() {});
        _resultado =
            await _canal.invokeMethod<String>('testar', endereco) ?? 'Sem resposta.';
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Testar o Bluetooth'), actions: [
          IconButton(
              tooltip: 'Atualizar a lista',
              icon: const Icon(Icons.refresh),
              onPressed: _indo ? null : _listar)
        ]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text(
              'Pareie o celular com o notebook nas configurações de Bluetooth e toque no nome dele aqui.'),
          // Sempre no lugar: se entrasse só durante o teste, a lista desceria e o
          // destaque do toque iria parar no aparelho de cima.
          Opacity(
              opacity: _indo ? 1 : 0,
              child: LinearProgressIndicator(value: _indo ? null : 0)),
          for (final a in _aparelhos)
            ListTile(
                key: ValueKey(a['endereco']),
                selected: a['endereco'] == _escolhido,
                leading: const Icon(Icons.computer),
                title: Text('${a['nome']}'),
                onTap: _indo
                    ? null
                    : () => _testar('${a['endereco']}', '${a['nome']}')),
          const SizedBox(height: 12),
          SelectableText(_resultado, style: const TextStyle(fontSize: 18)),
        ]),
      );
}
