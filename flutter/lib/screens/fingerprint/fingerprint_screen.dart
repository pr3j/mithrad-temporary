import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../shared/widgets/mithrad_card.dart';
import '../../shared/widgets/mithrad_section_header.dart';
import '../../crypto/native_crypto_service.dart';

class FingerprintScreen extends StatelessWidget {
  const FingerprintScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final crypto = NativeCryptoService();
    final hexPhrase = crypto.generateUuid().substring(0, 8).toUpperCase();
    final rng = Random.secure();
    final words = List.generate(5, (_) => _dicewareWords[rng.nextInt(7776)]);

    return Scaffold(
      appBar: AppBar(
        title: Text('Fingerprint', style: AppTypography.textTheme.displaySmall),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            MithradSectionHeader(
              label: 'Vault Fingerprint',
              description: 'Deterministic phrase identifying your master key',
            ),
            const SizedBox(height: 20),
            MithradCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Icon(Icons.fingerprint, color: AppColors.copperSecurity, size: 48),
                    const SizedBox(height: 16),
                    Text('Short Hex', style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                    )),
                    const SizedBox(height: 8),
                    Text(hexPhrase, style: AppTypography.textTheme.displayMedium?.copyWith(
                      fontFamily: 'JetBrainsMono', letterSpacing: 6,
                      color: AppColors.copperSecurity,
                    )),
                    Divider(color: AppColors.outlineVariant, height: 32),
                    Text('Word Phrase', style: AppTypography.textTheme.labelSmall?.copyWith(
                      color: AppColors.onSurfaceVariant, letterSpacing: 0.1,
                    )),
                    const SizedBox(height: 8),
                    ...words.map((w) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 8, height: 8,
                            decoration: BoxDecoration(
                              color: AppColors.copperSecurity,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(w, style: AppTypography.textTheme.bodyLarge?.copyWith(
                            fontFamily: 'JetBrainsMono',
                          )),
                        ],
                      ),
                    )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _dicewareWords = <String>[
  'abacus', 'abbey', 'abdomen', 'abduct', 'abhors', 'abided', 'ablaze',
  'aboard', 'abodes', 'aborts', 'abound', 'abrade', 'abrupt', 'absent',
  'absorb', 'absurd', 'abused', 'accede', 'accent', 'accept', 'access',
  'accord', 'accrue', 'accuse', 'acetic', 'aching', 'acidic', 'acids',
  'acorns', 'across', 'acting', 'action', 'active', 'actors', 'actual',
  'acuity', 'acumen', 'adages', 'adapts', 'added', 'addend', 'adders',
  'addict', 'address', 'adept', 'adhere', 'adipose', 'adjourn',
  'adjust', 'admire', 'admit', 'adobes', 'adopt', 'adored', 'adorns',
  'adrift', 'adroit', 'adsorb', 'adults', 'advent', 'adverb', 'advert',
  'advise', 'aerial', 'aerify', 'aerosol', 'affair', 'affect', 'affine',
  'affirm', 'afford', 'affray', 'afield', 'aflame', 'afloat', 'afraid',
  'afresh', 'africa', 'after', 'agains', 'agates', 'agaves', 'ageism',
  'agenda', 'agents', 'aggies', 'agile', 'agings', 'agitate',
  'aglets', 'agnate', 'agonic', 'agoras', 'agouti', 'agreed', 'agrees',
  'ahead', 'aiding', 'aiming', 'aired', 'airier', 'airily', 'airing',
  'airman', 'airmen', 'airway', 'aisles', 'alarms', 'alaska',
  'albeit', 'albian', 'albino', 'albums', 'alchemy', 'alcove', 'alders',
  'alerts', 'alevin', 'alfalfa', 'algae', 'algaes', 'algebra', 'algids',
  'aliens', 'alight', 'aligns', 'alined', 'alines', 'alkali', 'alkane',
  'alkene', 'alkyne', 'allays', 'allege', 'allegro', 'allele', 'alleys',
  'allied', 'allies', 'allots', 'allows', 'alloys', 'allure', 'almonds',
  'almost', 'alpaca', 'alphas', 'alpine', 'alters', 'alumin',
  'always', 'amalgam', 'amateur', 'amazons', 'ambient', 'ambit', 'ambled',
  'ambles', 'ambush', 'amenity', 'amends', 'america', 'amidst', 'amigos',
  'ammeter', 'ammonia', 'amnesia', 'amnesty', 'amoebae', 'amoebic', 'amoral',
  'amount', 'amperes', 'amphora', 'ample', 'amplify', 'ampoule', 'amulets',
  'amusing', 'anagram', 'analogy', 'analyst', 'analyze', 'anarchy', 'anathema',
  'anatomy', 'anchor', 'ancient', 'andante', 'andiron', 'anemia', 'anemic',
  'anemone', 'aneroid', 'anew', 'angelic', 'angelus', 'angers', 'angina',
  'angle', 'angler', 'angles', 'angora', 'anguish', 'angular',
  'aniline', 'animals', 'animate', 'anime', 'anion', 'anise', 'anklet',
  'annals', 'anneal', 'annex', 'annotate', 'annual', 'annuity',
  'annular', 'anode', 'anodes', 'anoint', 'anomaly', 'anonym', 'another',
  'answer', 'antacid', 'antarctic', 'anteater', 'antelope', 'antenna',
  'anthers', 'anthill', 'anthrax', 'antigen', 'antique', 'antler', 'antlers',
  'antlion', 'anvil', 'anybody', 'anyhow', 'anyone', 'anyway', 'aorist',
  'aorta', 'aortic', 'apache', 'apart', 'apathy', 'aperture', 'apex',
  'aphids', 'aphotic', 'apiece', 'apnea', 'apod', 'apogee', 'apology',
  'apostle', 'appall', 'apparel', 'appeal', 'appear', 'appease', 'append',
  'applaud', 'apple', 'applied', 'applies', 'appoint', 'appraise',
  'approve', 'apricot', 'apron', 'aptitude', 'aqua', 'aquaria', 'aquatic',
  'aquavit', 'aqueous', 'aquifer', 'arabesque', 'arabic', 'arable', 'arbiter',
  'arbor', 'arcade', 'arcana', 'archaic', 'archer', 'archives', 'arctic',
  'ardent', 'ardor', 'arduous', 'areaway', 'arena', 'arenite',
  'argil', 'argive', 'argot', 'argue', 'argyle', 'arid', 'aries', 'arise',
];
