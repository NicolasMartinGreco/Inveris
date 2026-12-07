import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Venta (total o parcial) de una compra. Guarda una copia de los datos de
/// la compra para que el historial no dependa de ella.
class Sale {
  const Sale({
    this.id,
    required this.purchaseId,
    required this.ticker,
    required this.market,
    required this.assetType,
    required this.currency,
    required this.brokerName,
    required this.quantity,
    required this.buyPrice,
    required this.sellPrice,
    required this.buyDate,
    required this.saleDate,
    required this.buyCommission,
    required this.saleCommission,
    required this.createdAt,
    this.refTicker,
    this.refBuyClose,
    this.refSellClose,
  });

  final String? id;
  final String purchaseId;
  final String ticker;
  final Market market;
  final AssetType assetType;
  final String currency;
  final String brokerName;

  /// Cantidad vendida en esta operación.
  final double quantity;
  final double buyPrice;
  final double sellPrice;
  final DateTime buyDate;
  final DateTime saleDate;

  /// Parte proporcional de la comisión de compra que corresponde a lo vendido.
  /// Se guarda para poder incluir comisiones en el análisis más adelante.
  final double buyCommission;
  final double saleCommission;
  final DateTime createdAt;

  /// Comparación guardada al vender (null si no estaba activada): la acción
  /// de referencia y sus cierres del día de la compra y del día de la venta.
  /// Se guarda tal cual estaba para que el historial no cambie si después se
  /// elige otra referencia.
  final String? refTicker;
  final double? refBuyClose;
  final double? refSellClose;

  /// Ganancia o pérdida bruta (sin comisiones, como se pidió por ahora).
  double get resultAmount => (sellPrice - buyPrice) * quantity;

  /// Rendimiento % del precio de venta contra el de compra.
  double get resultPct => buyPrice == 0 ? 0 : (sellPrice / buyPrice - 1) * 100;

  /// Rendimiento % de la acción de referencia entre la compra y la venta.
  double? get refPct {
    final buy = refBuyClose;
    final sell = refSellClose;
    if (buy == null || sell == null || buy <= 0) return null;
    return (sell / buy - 1) * 100;
  }

  factory Sale.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    final market =
        enumByName(Market.values, d['market'] as String?, Market.byma);
    return Sale(
      id: doc.id,
      purchaseId: (d['purchaseId'] as String?) ?? '',
      ticker: (d['ticker'] as String?) ?? '',
      market: market,
      assetType: enumByName(
          AssetType.values, d['assetType'] as String?, AssetType.stock),
      currency: (d['currency'] as String?) ?? market.currency,
      brokerName: (d['brokerName'] as String?) ?? '',
      quantity: (d['quantity'] as num?)?.toDouble() ?? 0,
      buyPrice: (d['buyPrice'] as num?)?.toDouble() ?? 0,
      sellPrice: (d['sellPrice'] as num?)?.toDouble() ?? 0,
      buyDate: (d['buyDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      saleDate: (d['saleDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      buyCommission: (d['buyCommission'] as num?)?.toDouble() ?? 0,
      saleCommission: (d['saleCommission'] as num?)?.toDouble() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      refTicker: d['refTicker'] as String?,
      refBuyClose: (d['refBuyClose'] as num?)?.toDouble(),
      refSellClose: (d['refSellClose'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toMap() => {
        'purchaseId': purchaseId,
        'ticker': ticker,
        'market': market.name,
        'assetType': assetType.name,
        'currency': currency,
        'brokerName': brokerName,
        'quantity': quantity,
        'buyPrice': buyPrice,
        'sellPrice': sellPrice,
        'buyDate': Timestamp.fromDate(buyDate),
        'saleDate': Timestamp.fromDate(saleDate),
        'buyCommission': buyCommission,
        'saleCommission': saleCommission,
        'createdAt': Timestamp.fromDate(createdAt),
        if (refTicker != null) 'refTicker': refTicker,
        if (refBuyClose != null) 'refBuyClose': refBuyClose,
        if (refSellClose != null) 'refSellClose': refSellClose,
      };
}
