import 'package:flutter/material.dart';

/// Semantic cricket colors and surface tokens shared across dark and light modes.
@immutable
class CricketPalette extends ThemeExtension<CricketPalette> {
  final Color accent;
  final Color accentSoft;
  final Color four;
  final Color six;
  final Color wicket;
  final Color wide;
  final Color noBall;
  final Color bye;
  final Color legBye;
  final Color gold;
  final Color goldSoft;
  final Color positive;
  final Color negative;
  final Color tableHeader;
  final Color tableRowAlt;
  final Color cardBorder;

  const CricketPalette({
    required this.accent,
    required this.accentSoft,
    required this.four,
    required this.six,
    required this.wicket,
    required this.wide,
    required this.noBall,
    required this.bye,
    required this.legBye,
    required this.gold,
    required this.goldSoft,
    required this.positive,
    required this.negative,
    required this.tableHeader,
    required this.tableRowAlt,
    required this.cardBorder,
  });

  static const dark = CricketPalette(
    accent: Color(0xFF22C55E),
    accentSoft: Color(0x2622C55E),
    four: Color(0xFF1E88E5),
    six: Color(0xFF8E24AA),
    wicket: Color(0xFFE53935),
    wide: Color(0xFFEF6C00),
    noBall: Color(0xFFF9A825),
    bye: Color(0xFF00897B),
    legBye: Color(0xFF0097A7),
    gold: Color(0xFFFFB300),
    goldSoft: Color(0x24FFB300),
    positive: Color(0xFF4ADE80),
    negative: Color(0xFFF87171),
    tableHeader: Color(0xFF1C1F24),
    tableRowAlt: Color(0x0AFFFFFF),
    cardBorder: Color(0x22FFFFFF),
  );

  static const light = CricketPalette(
    accent: Color(0xFF15803D),
    accentSoft: Color(0x1F15803D),
    four: Color(0xFF1565C0),
    six: Color(0xFF7B1FA2),
    wicket: Color(0xFFC62828),
    wide: Color(0xFFE65100),
    noBall: Color(0xFFEF6C00),
    bye: Color(0xFF00796B),
    legBye: Color(0xFF00838F),
    gold: Color(0xFFB45309),
    goldSoft: Color(0x1FD97706),
    positive: Color(0xFF15803D),
    negative: Color(0xFFDC2626),
    tableHeader: Color(0xFFE9ECEF),
    tableRowAlt: Color(0x08000000),
    cardBorder: Color(0x1F000000),
  );

  @override
  CricketPalette copyWith({
    Color? accent,
    Color? accentSoft,
    Color? four,
    Color? six,
    Color? wicket,
    Color? wide,
    Color? noBall,
    Color? bye,
    Color? legBye,
    Color? gold,
    Color? goldSoft,
    Color? positive,
    Color? negative,
    Color? tableHeader,
    Color? tableRowAlt,
    Color? cardBorder,
  }) =>
      CricketPalette(
        accent: accent ?? this.accent,
        accentSoft: accentSoft ?? this.accentSoft,
        four: four ?? this.four,
        six: six ?? this.six,
        wicket: wicket ?? this.wicket,
        wide: wide ?? this.wide,
        noBall: noBall ?? this.noBall,
        bye: bye ?? this.bye,
        legBye: legBye ?? this.legBye,
        gold: gold ?? this.gold,
        goldSoft: goldSoft ?? this.goldSoft,
        positive: positive ?? this.positive,
        negative: negative ?? this.negative,
        tableHeader: tableHeader ?? this.tableHeader,
        tableRowAlt: tableRowAlt ?? this.tableRowAlt,
        cardBorder: cardBorder ?? this.cardBorder,
      );

  @override
  CricketPalette lerp(covariant ThemeExtension<CricketPalette>? other, double t) {
    if (other is! CricketPalette) return this;
    return CricketPalette(
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      four: Color.lerp(four, other.four, t)!,
      six: Color.lerp(six, other.six, t)!,
      wicket: Color.lerp(wicket, other.wicket, t)!,
      wide: Color.lerp(wide, other.wide, t)!,
      noBall: Color.lerp(noBall, other.noBall, t)!,
      bye: Color.lerp(bye, other.bye, t)!,
      legBye: Color.lerp(legBye, other.legBye, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      goldSoft: Color.lerp(goldSoft, other.goldSoft, t)!,
      positive: Color.lerp(positive, other.positive, t)!,
      negative: Color.lerp(negative, other.negative, t)!,
      tableHeader: Color.lerp(tableHeader, other.tableHeader, t)!,
      tableRowAlt: Color.lerp(tableRowAlt, other.tableRowAlt, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
    );
  }
}

extension CricketThemeContext on BuildContext {
  CricketPalette get cp =>
      Theme.of(this).extension<CricketPalette>() ?? CricketPalette.dark;
  ColorScheme get cs => Theme.of(this).colorScheme;
}

const kTabularNumbers = [FontFeature.tabularFigures()];
