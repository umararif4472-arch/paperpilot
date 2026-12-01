import 'package:flutter_test/flutter_test.dart';
import 'package:paperpilot/data/models/profile_model.dart';

void main() {
  group('CMS roll number pattern', () {
    test('accepts the university format', () {
      expect(ProfileModel.isValidRoll('F24-BSSE-0072'), isTrue);
      expect(ProfileModel.isValidRoll('f24-bsse-0072'), isTrue);
      expect(ProfileModel.isValidRoll(' F23-BSCS-1234 '), isTrue);
    });

    test('rejects malformed roll numbers', () {
      expect(ProfileModel.isValidRoll('F24BSSE0072'), isFalse);
      expect(ProfileModel.isValidRoll('24-BSSE-0072'), isFalse);
      expect(ProfileModel.isValidRoll('F24-BSSE-072'), isFalse);
      expect(ProfileModel.isValidRoll('hello'), isFalse);
      expect(ProfileModel.isValidRoll(''), isFalse);
    });

    test('normalizes to uppercase', () {
      expect(ProfileModel.normalizeRoll(' f24-bsse-0072 '), 'F24-BSSE-0072');
    });
  });

  test('profile initials', () {
    const p = ProfileModel(name: 'Umar Arif Rana', authType: 'cms');
    expect(p.initials, 'UR');
  });
}
