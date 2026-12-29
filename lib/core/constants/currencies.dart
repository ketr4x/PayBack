class CurrencyConfig {
  const CurrencyConfig({
    required this.code,
    required this.symbol,
    required this.name,
    required this.symbolAfter,
    this.decimalSeparator = '.',
    this.thousandsSeparator = ',',
  });

  final String code;
  final String symbol;
  final String name;
  final bool symbolAfter;
  final String decimalSeparator;
  final String thousandsSeparator;

  static const pln = CurrencyConfig(
    code: 'PLN',
    symbol: 'zł',
    name: 'Polish Złoty',
    symbolAfter: true,
    decimalSeparator: ',',
    thousandsSeparator: ' ',
  );

  static const eur = CurrencyConfig(
    code: 'EUR',
    symbol: '€',
    name: 'Euro',
    symbolAfter: true,
    decimalSeparator: ',',
    thousandsSeparator: ' ',
  );

  static const usd = CurrencyConfig(
    code: 'USD',
    symbol: '\$',
    name: 'US Dollar',
    symbolAfter: false,
    decimalSeparator: '.',
    thousandsSeparator: ',',
  );

  static const gbp = CurrencyConfig(
    code: 'GBP',
    symbol: '£',
    name: 'British Pound',
    symbolAfter: false,
    decimalSeparator: '.',
    thousandsSeparator: ',',
  );

  static const chf = CurrencyConfig(
    code: 'CHF',
    symbol: 'CHF',
    name: 'Swiss Franc',
    symbolAfter: true,
    decimalSeparator: '.',
    thousandsSeparator: ' ',
  );

  static const czk = CurrencyConfig(
    code: 'CZK',
    symbol: 'Kč',
    name: 'Czech Koruna',
    symbolAfter: true,
    decimalSeparator: ',',
    thousandsSeparator: ' ',
  );

  static const List<CurrencyConfig> presets = [
    pln,
    eur,
    usd,
    gbp,
    chf,
    czk,
  ];

  static CurrencyConfig fromCode(String code) {
    return presets.firstWhere(
      (c) => c.code.toUpperCase() == code.toUpperCase(),
      orElse: () => pln,
    );
  }
}
