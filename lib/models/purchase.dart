import 'package:cloud_firestore/cloud_firestore.dart';

import 'enums.dart';

/// Una compra = una posición independiente (aunque sea el mismo ticker).
class Purchase {
  const Purchase({
    this.id,
    required this.brokerId,
    required this.brokerName,
    required this.ticker,
    required this.market,
    required this.assetType,
    required this.currency,
    required this.quantity,
    required this.pricePerShare,
    required this.purchaseDate,
    required this.commission,
    this.cedearRatio,
    this.soldQuantity = 0,
    required this.createdAt,
  });

  final String? id;
  final String brokerId;
  final String brokerName;
  final String ticker;
  final Market market;
  final AssetType assetType;

  /// `ARS` o `USD`: moneda en la que se cargó la compra.
  final String currency;
  final double quantity;
  final double pricePerShare;
  final DateTime purchaseDate;

  /// Costo de la compra (comisión + derechos + IVA), en [currency].
  final double commission;

  /// Solo CEDEARs: cantidad de CEDEARs que equivalen a 1 acción original.
  final double? cedearRatio;

  /// Cantidad ya vendida de esta compra.
  final double soldQuantity;
  final DateTime createdAt;

  double get remaining => quantity - soldQuantity;

  /// Sigue en cartera (queda algo sin vender).
  bool get isOpen => remaining > 1e-9;

  /// Monto invertido en la compra, sin comisión.
  double get invested => quantity * pricePerShare;

  factory Purchase.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    final market =
        enumByName(Market.values, d['market'] as String?, Market.byma);
    return Purchase(
      id: doc.id,
      brokerId: (d['brokerId'] as String?) ?? '',
      brokerName: (d['brokerName'] as String?) ?? '',
      ticker: (d['ticker'] as String?) ?? '',
      market: market,
      assetType: enumByName(
          AssetType.values, d['assetType'] as String?, AssetType.stock),
      currency: (d['currency'] as String?) ?? market.currency,
      quantity: (d['quantity'] as num?)?.toDouble() ?? 0,
      pricePerShare: (d['pricePerShare'] as num?)?.toDouble() ?? 0,
      purchaseDate:
          (d['purchaseDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      commission: (d['commission'] as num?)?.toDouble() ?? 0,
      cedearRatio: (d['cedearRatio'] as num?)?.toDouble(),
      soldQuantity: (d['soldQuantity'] as num?)?.toDouble() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
        'brokerId': brokerId,
        'brokerName': brokerName,
        'ticker': ticker,
        'market': market.name,
        'assetType': assetType.name,
        'currency': currency,
        'quantity': quantity,
        'pricePerShare': pricePerShare,
        'purchaseDate': Timestamp.fromDate(purchaseDate),
        'commission': commission,
        'cedearRatio': cedearRatio,
        'soldQuantity': soldQuantity,
        'createdAt': Timestamp.fromDate(createdAt),
      };
}
