/// Streaming a game from a paired Caskade instance to this phone, through
/// the phone's own Moonlight app.
library;

/// Why a host refused a Moonlight pairing code relayed from this phone
/// (`CompanionCommand::PairStream`), by its wire `code`.
enum StreamPairRefusalCode {
  notHosting('notHosting'),
  noPairRequest('noPairRequest'),
  severalPairRequests('severalPairRequests'),
  invalidCode('invalidCode'),
  disabled('disabled'),
  forbidden('forbidden'),
  unavailable('unavailable');

  const StreamPairRefusalCode(this.wireName);

  final String wireName;

  static StreamPairRefusalCode? tryParse(String? raw) {
    for (final code in values) {
      if (code.wireName == raw) return code;
    }
    return null;
  }
}

final RegExp _pairingCode = RegExp(r'^[0-9]{4}$');

/// Whether [code] has the shape of the code Moonlight shows while pairing:
/// four digits.
bool isStreamPairingCode(String code) => _pairingCode.hasMatch(code.trim());
