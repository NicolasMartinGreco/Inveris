import 'package:cloud_firestore/cloud_firestore.dart';

/// Broker con su tabla de costos (editable por el usuario).
class Broker {
  const Broker({
    this.id,
    required this.name,
    this.commissionPct = 0,
    this.marketFeesPct = 0,
    this.ivaPct = 21,
  });

  final String? id;
  final String name;

  /// Comisión del broker, en % sobre el monto de la operación.
  final double commissionPct;

  /// Derechos de mercado, en % sobre el monto de la operación.
  final double marketFeesPct;

  /// IVA, en %, que se aplica sobre la comisión y los derechos.
  final double ivaPct;

  bool get hasFees => commissionPct > 0 || marketFeesPct > 0;

  /// Costo total estimado de operar [gross] (monto bruto):
  /// (comisión% + derechos%) × monto × (1 + IVA%).
  double feeFor(double gross) =>
      gross * (commissionPct + marketFeesPct) / 100 * (1 + ivaPct / 100);

  factory Broker.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return Broker(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      commissionPct: (d['commissionPct'] as num?)?.toDouble() ?? 0,
      marketFeesPct: (d['marketFeesPct'] as num?)?.toDouble() ?? 0,
      ivaPct: (d['ivaPct'] as num?)?.toDouble() ?? 21,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'commissionPct': commissionPct,
        'marketFeesPct': marketFeesPct,
        'ivaPct': ivaPct,
      };
}
