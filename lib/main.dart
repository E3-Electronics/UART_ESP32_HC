import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const UartHcApp());

class UartHcApp extends StatelessWidget {
  const UartHcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UART_HC_v1',
      theme: ThemeData.dark(),
      home: const UartHome(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class UartHome extends StatefulWidget {
  const UartHome({super.key});

  @override
  State<UartHome> createState() => _UartHomeState();
}

class _UartHomeState extends State<UartHome> {
  static const _ch = MethodChannel('tty_sender/serial');

  final _textCtrl = TextEditingController();
  String _status = 'Not initialized';
  List<String> _ports = const [];
  String _port = '/dev/ttyS0';
  bool _addNewline = true;

  bool _lockClosed = false;
  bool _buzzerOn = false;
  String _doorText = 'Puerta: (sin datos)';

  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _refreshPorts();
  }

  Future<void> _refreshPorts() async {
    try {
      final List<dynamic> res = await _ch.invokeMethod('listPorts');
      final ports = res.map((e) => e.toString()).toList();
      setState(() {
        _ports = ports.isEmpty ? const ['/dev/ttyS0'] : ports;
        if (!_ports.contains(_port)) _port = _ports.first;
      });
    } catch (e) {
      setState(() => _status = 'listPorts error: $e');
    }
  }

  Future<void> _initPort() async {
    try {
      final String msg = await _ch.invokeMethod('init', {'port': _port, 'baud': 115200});
      setState(() => _status = msg);
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(const Duration(milliseconds: 200), (_) => _pollRx());
    } catch (e) {
      setState(() => _status = 'init error: $e');
    }
  }

  Future<void> _pollRx() async {
    try {
      final String rx = await _ch.invokeMethod('readAvailable', {'port': _port});
      if (rx.isEmpty) return;
      if (rx.contains('DOOR:OPEN')) {
        if (_doorText != 'Puerta Abierta') setState(() => _doorText = 'Puerta Abierta');
      } else if (rx.contains('DOOR:CLOSED')) {
        if (_doorText != 'Puerta Cerrada') setState(() => _doorText = 'Puerta Cerrada');
      }
    } catch (_) {}
  }

  Future<void> _sendText(String txt) async {
    if (txt.isEmpty) return;
    try {
      final String msg = await _ch.invokeMethod('send', {
        'port': _port,
        'text': txt,
        'newline': _addNewline,
      });
      setState(() => _status = msg);
    } catch (e) {
      setState(() => _status = 'send error: $e');
    }
  }

  Future<void> _sendLock(bool closed) async => _sendText('LOCK=${closed ? 1 : 0}');
  Future<void> _sendBuzzer(bool on) async => _sendText('BUZ=${on ? 1 : 0}');

  @override
  void dispose() {
    _pollTimer?.cancel();
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('UART_HC_v1')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _port,
                    decoration: const InputDecoration(labelText: 'UART/TTY port'),
                    items: _ports.map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
                    onChanged: (v) => setState(() => _port = v ?? _port),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: 'Refresh ports',
                  onPressed: _refreshPorts,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: _addNewline,
              onChanged: (v) => setState(() => _addNewline = v),
              title: const Text('Append newline (\\n)'),
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _initPort,
              child: const Text('INIT (stty 115200 8N1)'),
            ),
            const SizedBox(height: 12),

            TextField(
              controller: _textCtrl,
              decoration: const InputDecoration(
                labelText: 'Text to send',
                border: OutlineInputBorder(),
              ),
              minLines: 1,
              maxLines: 3,
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () => _sendText(_textCtrl.text),
              child: const Text('SEND TEXT'),
            ),
            const SizedBox(height: 12),
            Text('Status: $_status'),
            const Divider(height: 24),

            SwitchListTile(
              value: _lockClosed,
              onChanged: (v) {
                setState(() => _lockClosed = v);
                _sendLock(v);
              },
              title: const Text('Cerradura'),
              subtitle: Text(_lockClosed ? 'Cerrar (1=Cerrado)' : 'Abrir (0=Abierto)'),
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_doorText),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              value: _buzzerOn,
              onChanged: (v) {
                setState(() => _buzzerOn = v);
                _sendBuzzer(v);
              },
              title: const Text('Buzzer ON/OFF'),
              subtitle: Text(_buzzerOn ? 'ON (1)' : 'OFF (0)'),
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
      ),
    );
  }
}
