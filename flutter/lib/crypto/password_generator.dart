import 'dart:math';

enum PasswordMode { random, diceware, pin, pronounceable, appleStyle }

class PasswordGenerator {
  PasswordGenerator._();

  static final _rng = Random.secure();

  static GeneratedPassword generate({
    PasswordMode mode = PasswordMode.random,
    int length = 24,
    bool uppercase = true,
    bool lowercase = true,
    bool digits = true,
    bool symbols = true,
    bool excludeAmbiguous = false,
    int wordCount = 6,
    String separator = '-',
  }) {
    switch (mode) {
      case PasswordMode.random:
        return _random(length, uppercase, lowercase, digits, symbols, excludeAmbiguous);
      case PasswordMode.diceware:
        return _diceware(wordCount, separator);
      case PasswordMode.pin:
        return _pin(length == 24 ? 6 : length.clamp(4, 12));
      case PasswordMode.pronounceable:
        return _pronounceable(length);
      case PasswordMode.appleStyle:
        return _appleStyle(wordCount);
    }
  }

  static GeneratedPassword _random(int len, bool up, bool low, bool dig, bool sym, bool noAmbig) {
    final pool = StringBuffer();
    if (up) pool.write('ABCDEFGHIJKLMNOPQRSTUVWXYZ');
    if (low) pool.write('abcdefghijklmnopqrstuvwxyz');
    if (dig) pool.write('0123456789');
    if (sym) pool.write(r'!@#$%^&*()-_=+[]{}|;:,.<>?/~');

    var chars = pool.toString();
    if (noAmbig) chars = chars.replaceAll(RegExp(r'[l1Io0O]'), '');

    final result = StringBuffer();
    for (var i = 0; i < len; i++) {
      result.write(chars[_rng.nextInt(chars.length)]);
    }
    return GeneratedPassword(
      password: result.toString(),
      entropy: _entropyRandom(len, up, low, dig, sym),
      mode: PasswordMode.random,
    );
  }

  static GeneratedPassword _diceware(int count, String sep) {
    final words = List.generate(count, (_) => _dicewareList[_rng.nextInt(_dicewareList.length)]);
    return GeneratedPassword(
      password: words.join(sep),
      entropy: (count * 12.92).roundToDouble(),
      mode: PasswordMode.diceware,
    );
  }

  static GeneratedPassword _pin(int len) {
    final result = List.generate(len, (_) => _rng.nextInt(10).toString()).join();
    return GeneratedPassword(
      password: result,
      entropy: (len * 3.32).roundToDouble(),
      mode: PasswordMode.pin,
    );
  }

  static GeneratedPassword _pronounceable(int len) {
    const vowels = 'aeiou';
    const consonants = 'bcdfghjklmnpqrstvwxyz';
    final result = StringBuffer();
    for (var i = 0; i < len; i++) {
      result.write(i.isEven
          ? consonants[_rng.nextInt(consonants.length)]
          : vowels[_rng.nextInt(vowels.length)]);
    }
    return GeneratedPassword(
      password: result.toString(),
      entropy: (len * 2.58).roundToDouble(),
      mode: PasswordMode.pronounceable,
    );
  }

  static GeneratedPassword _appleStyle(int count) {
    final words = List.generate(count, (_) => _dicewareList[_rng.nextInt(_dicewareList.length)]);
    final formatted = words.map((w) {
      final i = _rng.nextInt(w.length);
      return w.replaceRange(i, i + 1, w[i].toUpperCase());
    }).join('');
    final nums = (_rng.nextInt(8999) + 1000).toString();
    final special = '!@#\$%^&*'[_rng.nextInt(8)];
    return GeneratedPassword(
      password: '$formatted$nums$special',
      entropy: (count * 12.92 + 13.29 + 3.0).roundToDouble(),
      mode: PasswordMode.appleStyle,
    );
  }

  static double _entropyRandom(int len, bool up, bool low, bool dig, bool sym) {
    int pool = 0;
    if (up) pool += 26;
    if (low) pool += 26;
    if (dig) pool += 10;
    if (sym) pool += 24;
    if (pool == 0) pool = 1;
    return (len * (log(pool) / ln2));
  }

  static const _dicewareList = [
    'abacus', 'abbey', 'abdomen', 'abduct', 'abhors', 'abided', 'ablaze',
    'aboard', 'abodes', 'aborts', 'abound', 'abrade', 'abrupt', 'absent',
    'absorb', 'absurd', 'abused', 'accede', 'accent', 'accept', 'access',
    'accord', 'accrue', 'accuse', 'acetic', 'aching', 'acidic', 'acorns',
    'across', 'acting', 'action', 'active', 'actors', 'actual', 'acuity',
    'acumen', 'adages', 'adapts', 'addend', 'adders', 'addict', 'address',
    'adept', 'adhere', 'adjust', 'admire', 'admit', 'adobes', 'adopt',
    'adored', 'adorns', 'adrift', 'adroit', 'adsorb', 'adults', 'advent',
    'adverb', 'advert', 'advise', 'aerial', 'aerosol', 'affair', 'affect',
    'affirm', 'afford', 'afloat', 'afraid', 'africa', 'agenda', 'agents',
    'agile', 'agitate', 'agreed', 'agrees', 'aiding', 'aiming', 'aired',
    'alarms', 'alaska', 'albeit', 'albino', 'albums', 'alchemy', 'alcove',
    'alerts', 'alfalfa', 'algebra', 'aliens', 'alight', 'aligns', 'alkali',
    'allays', 'allege', 'allele', 'allied', 'allies', 'allots', 'allows',
    'alloys', 'allure', 'almonds', 'almost', 'alpaca', 'alphas', 'alpine',
    'alters', 'always', 'amalgam', 'amateur', 'ambient', 'ambush', 'amenity',
    'amends', 'america', 'ammeter', 'ammonia', 'amnesia', 'amnesty', 'amoeba',
    'amoral', 'amount', 'amphora', 'ample', 'amplify', 'amusing', 'analogy',
    'analyst', 'analyze', 'anarchy', 'anatomy', 'anchor', 'ancient', 'anemia',
    'anemone', 'angelic', 'angers', 'angina', 'angled', 'angler', 'angles',
    'angora', 'anguish', 'angular', 'aniline', 'animals', 'animate', 'anime',
    'anklet', 'annals', 'anneal', 'annex', 'annual', 'annuity', 'anode',
    'anoint', 'anomaly', 'answer', 'antacid', 'antelope', 'antenna', 'anthem',
    'anthill', 'anthrax', 'antigen', 'antique', 'antler', 'anvil', 'anybody',
    'anyhow', 'anyone', 'anyway', 'aorta', 'apache', 'apart', 'apathy',
    'aperture', 'aphids', 'apiece', 'apnea', 'apogee', 'apology', 'apostle',
    'appall', 'apparel', 'appeal', 'appear', 'appease', 'append', 'applaud',
    'apple', 'applied', 'applies', 'appoint', 'approve', 'apricot', 'apron',
    'aqua', 'aquatic', 'arabic', 'arable', 'arbiter', 'arbor', 'arcade',
    'archer', 'arctic', 'ardent', 'ardor', 'arena', 'argue', 'argyle',
    'arid', 'aries', 'arise', 'arisen', 'armada', 'armband', 'armchair',
    'armed', 'armful', 'armies', 'armlet', 'armoire', 'armor', 'armpit',
    'aroma', 'arose', 'around', 'arouse', 'arrange', 'array', 'arrest',
    'arrive', 'arrow', 'arsenal', 'arsenic', 'arson', 'artery', 'artful',
    'article', 'artist', 'ascend', 'ascent', 'ascii', 'ascot', 'ascribe',
    'aseptic', 'ashamed', 'ashen', 'ashes', 'ashore', 'asian', 'aside',
    'asleep', 'aspect', 'aspire', 'assail', 'assault', 'assent', 'assert',
    'assess', 'assign', 'assist', 'assume', 'assure', 'asthma', 'astral',
    'astray', 'astute', 'asylum', 'athens', 'athlete', 'atlas', 'atomic',
    'atrium', 'attach', 'attack', 'attain', 'attend', 'attic', 'attire',
    'attune', 'auburn', 'auction', 'audible', 'audit', 'augment', 'august',
    'aurora', 'austere', 'author', 'autism', 'autumn', 'avalanche', 'avenue',
    'aerial', 'aerosol', 'affair', 'affect', 'affirm', 'afford', 'afield',
    'aflame', 'afloat', 'afraid', 'afresh', 'after', 'against', 'agate',
    'agave', 'ageism', 'agenda', 'agent', 'aghast', 'agile', 'aging',
    'aglow', 'agnate', 'agony', 'agouti', 'agreed', 'agrees', 'ahead',
    'aiding', 'aiming', 'aired', 'airier', 'airily', 'airing', 'airman',
    'airmen', 'airway', 'aisle', 'alarms', 'alaska', 'albeit', 'albian',
    'albino', 'album', 'alchemy', 'alcove', 'alder', 'alert', 'alfalfa',
    'algae', 'algebra', 'alias', 'alibi', 'alien', 'alight', 'align',
    'alike', 'alive', 'alkali', 'allay', 'allege', 'alley', 'allied',
    'allies', 'allot', 'allow', 'alloy', 'allure', 'almond', 'almost',
    'alpaca', 'alpha', 'alpine', 'altar', 'alter', 'always', 'amaze',
    'amazon', 'amber', 'ambient', 'amble', 'ambush', 'amen', 'amend',
    'amidst', 'amigo', 'ammo', 'amnesia', 'amnesty', 'amoeba', 'amok',
    'among', 'amoral', 'amount', 'amperes', 'amphora', 'ample', 'amply',
    'amuse', 'anagram', 'analogy', 'analyst', 'analyze', 'anarch', 'anathema',
    'anatomy', 'ancestor', 'anchor', 'ancient', 'andiron', 'anemia', 'anemic',
    'anemone', 'angel', 'anger', 'angle', 'angler', 'angora', 'anguish',
    'aniline', 'animal', 'animate', 'anime', 'anion', 'ankle', 'anklet',
    'annals', 'anneal', 'annex', 'annual', 'annuity', 'anode', 'anoint',
    'anomaly', 'answer', 'antacid', 'anthem', 'anthill', 'anthrax', 'antler',
    'anvil', 'anybody', 'anyhow', 'anyone', 'anyway', 'aorta', 'apache',
    'apart', 'apathy', 'apex', 'aphid', 'apiece', 'apnea', 'apogee',
    'apology', 'apostle', 'appall', 'apparel', 'appeal', 'appear', 'append',
    'applaud', 'apple', 'applied', 'applies', 'appoint', 'approve', 'apricot',
    'apron', 'aqua', 'aquatic', 'arabic', 'arable', 'arbiter', 'arbor',
    'arcade', 'archer', 'arctic', 'ardent', 'ardor', 'arena', 'argue',
    'arid', 'aries', 'arise', 'arisen', 'armada', 'armband', 'armchair',
    'armed', 'armful', 'armies', 'armlet', 'armoire', 'armor', 'armpit',
    'aroma', 'arose', 'around', 'arouse', 'arrange', 'array', 'arrest',
    'arrive', 'arrow', 'arsenal', 'arsenic', 'arson', 'artful', 'article',
    'artist', 'ascend', 'ascent', 'ascii', 'ascot', 'ascribe', 'aseptic',
    'ashamed', 'ashen', 'ashes', 'ashore', 'aside', 'asleep', 'aspect',
    'aspire', 'assail', 'assault', 'assent', 'assert', 'assess', 'assign',
    'assist', 'assume', 'assure', 'asthma', 'astral', 'astray', 'astute',
    'asylum', 'athens', 'athlete', 'atlas', 'atomic', 'atrium', 'attach',
    'attack', 'attain', 'attend', 'attic', 'attire', 'attune', 'auburn',
    'auction', 'audible', 'audit', 'augment', 'august', 'aurora', 'austere',
    'author', 'autism', 'autumn', 'avalanche', 'avenue', 'average', 'avert',
    'avian', 'aviary', 'avocado', 'avoid', 'awake', 'awaken', 'award',
    'aware', 'awash', 'awful', 'awhile', 'awkward', 'awning', 'awoke',
    'axial', 'axiom', 'azure',
  ];
}

class GeneratedPassword {
  final String password;
  final double entropy;
  final PasswordMode mode;

  const GeneratedPassword({
    required this.password,
    required this.entropy,
    required this.mode,
  });

  String get strengthLabel {
    if (entropy >= 128) return 'Excellent';
    if (entropy >= 60) return 'Strong';
    if (entropy >= 36) return 'Fair';
    if (entropy >= 28) return 'Weak';
    return 'Very Weak';
  }

  double get strengthFraction => (entropy / 128).clamp(0, 1);

  String get modeLabel => switch (mode) {
        PasswordMode.random => 'Random',
        PasswordMode.diceware => 'Diceware',
        PasswordMode.pin => 'PIN',
        PasswordMode.pronounceable => 'Pronounceable',
        PasswordMode.appleStyle => 'Apple-Style',
      };
}
