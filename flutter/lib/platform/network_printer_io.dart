import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> sendNetworkPrinterText(String address, String text) async {
  Socket? socket;
  try {
    socket = await Socket.connect(
      address,
      9100,
      timeout: const Duration(seconds: 5),
    );
    socket.add([0x1B, 0x40, 0x1B, 0x61, 0x01, 0x1B, 0x45, 0x01]);
    socket.add(latin1.encode(text));
    socket.add([0x1B, 0x45, 0x00, 0x1B, 0x61, 0x00, 0x1D, 0x56, 0x00]);
    await socket.flush().timeout(const Duration(seconds: 5));
  } on SocketException catch (error) {
    throw Exception('Cannot connect to printer at $address: ${error.message}');
  } on TimeoutException {
    throw Exception('Printer at $address did not respond within 5 seconds.');
  } finally {
    socket?.destroy();
  }
}
