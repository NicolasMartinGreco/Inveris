import '../models/purchase.dart';

/// Rendimiento de una compra a partir del precio actual, en la moneda del
/// mercado. Los montos usan lo que queda en cartera (no lo ya vendido).
class PositionMetrics {
  const PositionMetrics({
    required this.purchase,
    required this.price,
    this.previousClose,
  });

  final Purchase purchase;
  final double price;
  final double? previousClose;

  double get value => price * purchase.remaining;

  /// Precio actual contra el precio de compra.
  double get totalPct => (price / purchase.pricePerShare - 1) * 100;
  double get totalAmount => (price - purchase.pricePerShare) * purchase.remaining;

  /// Precio actual contra el cierre de la rueda anterior.
  double? get dayPct {
    final prev = previousClose;
    if (prev == null || prev <= 0) return null;
    return (price / prev - 1) * 100;
  }

  double? get dayAmount {
    final prev = previousClose;
    if (prev == null || prev <= 0) return null;
    return (price - prev) * purchase.remaining;
  }
}

/// Valor de una compra expresado en la otra moneda (pesos ↔ dólares),
/// usando el dólar oficial de HOY para el precio actual y el dólar oficial
/// del DÍA DE LA COMPRA para el precio de compra.
class CurrencyView {
  const CurrencyView({
    required this.currency,
    required this.buyPrice,
    required this.nowPrice,
    required this.remaining,
  });

  /// Moneda en la que se expresan los valores.
  final String currency;
  final double buyPrice;
  final double nowPrice;
  final double remaining;

  double get value => nowPrice * remaining;
  double get pct => (nowPrice / buyPrice - 1) * 100;
  double get amount => (nowPrice - buyPrice) * remaining;

  factory CurrencyView.convert({
    required Purchase purchase,
    required double nowPrice,
    required double fxNow,
    required double fxBuy,
  }) {
    final fromArs = purchase.currency == 'ARS';
    return CurrencyView(
      currency: fromArs ? 'USD' : 'ARS',
      buyPrice: fromArs ? purchase.pricePerShare / fxBuy : purchase.pricePerShare * fxBuy,
      nowPrice: fromArs ? nowPrice / fxNow : nowPrice * fxNow,
      remaining: purchase.remaining,
    );
  }
}
