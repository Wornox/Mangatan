import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/modules/more/settings/player/providers/player_decoder_state_provider.dart';

void main() {
  test('automatic decoding on Windows stays out of the graphics driver', () {
    expect(resolveHwdecMode('auto', operatingSystem: 'windows'), 'no');
    // Synced from another device.
    expect(resolveHwdecMode('mediacodec', operatingSystem: 'windows'), 'no');
  });

  test('a hardware decoder chosen by name is used on Windows', () {
    expect(
      resolveHwdecMode('d3d11va-copy', operatingSystem: 'windows'),
      'd3d11va-copy',
    );
  });

  test('other systems keep their automatic decoder', () {
    expect(resolveHwdecMode('auto', operatingSystem: 'linux'), 'auto');
    expect(resolveHwdecMode('auto', operatingSystem: 'android'), 'auto');
    expect(
      resolveHwdecMode('d3d11va', operatingSystem: 'android'),
      'auto-safe',
    );
  });
}
