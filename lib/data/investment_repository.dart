import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/broker.dart';
import '../models/comparison_settings.dart';
import '../models/purchase.dart';
import '../models/sale.dart';

/// Acceso a los datos del usuario en Firestore.
///
/// Estructura (todo cuelga del uid, así cada cuenta ve solo lo suyo):
///   users/{uid}/brokers/{id}
///   users/{uid}/purchases/{id}
///   users/{uid}/sales/{id}
///
/// Firestore guarda una copia local en el celular: las lecturas y escrituras
/// funcionan sin internet y se sincronizan solas al volver la conexión.
class InvestmentRepository {
  InvestmentRepository._();

  static final InvestmentRepository instance = InvestmentRepository._();

  /// Brokers que se crean la primera vez que entra cada usuario.
  /// Las comisiones arrancan en 0: las completa el usuario con sus valores.
  static const Map<String, String> _defaultBrokers = {
    'bull-market': 'Bull Market',
    'iol': 'IOL InvertirOnline',
    'cocos': 'Cocos Capital',
  };

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _userDoc {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw StateError('No hay una sesión iniciada.');
    return _db.collection('users').doc(uid);
  }

  CollectionReference<Map<String, dynamic>> get _brokers =>
      _userDoc.collection('brokers');

  CollectionReference<Map<String, dynamic>> get _purchases =>
      _userDoc.collection('purchases');

  CollectionReference<Map<String, dynamic>> get _sales =>
      _userDoc.collection('sales');

  /// Con Firestore, un `await` de escritura espera la confirmación del
  /// servidor y, sin internet, no termina nunca. La escritura ya quedó en el
  /// celular y se envía sola después, así que esperamos unos segundos para
  /// detectar errores reales (por ejemplo, permisos) y seguimos.
  Future<void> _commit(Future<void> write) async {
    try {
      await write.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // Sin conexión: queda en cola y se sincroniza al volver.
    }
  }

  // ---------------------------------------------------------------- Brokers

  /// Crea los brokers iniciales una sola vez por usuario.
  Future<void> ensureDefaultBrokers() async {
    try {
      final user = _userDoc;
      final snap = await user.get();
      if (snap.data()?['brokersSeeded'] == true) return;

      final batch = _db.batch();
      _defaultBrokers.forEach((id, name) {
        batch.set(_brokers.doc(id), Broker(name: name).toMap());
      });
      batch.set(user, {'brokersSeeded': true}, SetOptions(merge: true));
      await _commit(batch.commit());
    } catch (_) {
      // Sin conexión y sin datos locales todavía: se reintenta en el
      // próximo ingreso.
    }
  }

  Stream<List<Broker>> watchBrokers() {
    return _brokers.orderBy('name').snapshots().map(
          (snap) => snap.docs.map(Broker.fromDoc).toList(),
        );
  }

  Future<Broker?> getBroker(String id) async {
    if (id.isEmpty) return null;
    final doc = await _brokers.doc(id).get();
    return doc.exists ? Broker.fromDoc(doc) : null;
  }

  /// Crea o actualiza un broker y devuelve su id.
  Future<String> saveBroker(Broker broker) async {
    final ref = broker.id == null ? _brokers.doc() : _brokers.doc(broker.id);
    await _commit(ref.set(broker.toMap()));
    return ref.id;
  }

  // -------------------------------------------------------------- Compras

  /// Compras que todavía tienen algo sin vender (la "tenencia" del Home),
  /// de la más nueva a la más vieja.
  Stream<List<Purchase>> watchOpenPurchases() {
    return _purchases
        .orderBy('purchaseDate', descending: true)
        .snapshots()
        .map((snap) =>
            snap.docs.map(Purchase.fromDoc).where((p) => p.isOpen).toList());
  }

  /// Borra una compra (por ejemplo, cargada con un error de tipeo).
  /// Solo para compras sin ventas: las ventas guardan su propia copia.
  Future<void> deletePurchase(String purchaseId) {
    return _commit(_purchases.doc(purchaseId).delete());
  }

  Future<void> addPurchase(Purchase purchase) {
    return _commit(_purchases.doc().set(purchase.toMap()));
  }

  // ----------------------------------------------------------- Comparación

  DocumentReference<Map<String, dynamic>> get _comparisonDoc =>
      _userDoc.collection('settings').doc('comparison');

  Stream<ComparisonSettings> watchComparison() {
    return _comparisonDoc
        .snapshots()
        .map((snap) => ComparisonSettings.fromMap(snap.data()));
  }

  Future<void> saveComparison(ComparisonSettings settings) {
    return _commit(_comparisonDoc.set(settings.toMap()));
  }

  /// Guarda el ratio de un CEDEAR en una compra existente.
  Future<void> updateCedearRatio(String purchaseId, double ratio) {
    return _commit(_purchases.doc(purchaseId).update({'cedearRatio': ratio}));
  }

  // --------------------------------------------------------------- Ventas

  Stream<List<Sale>> watchSales() {
    return _sales.orderBy('saleDate', descending: true).snapshots().map(
          (snap) => snap.docs.map(Sale.fromDoc).toList(),
        );
  }

  /// Registra una venta (total o parcial) y descuenta lo vendido de la compra.
  /// Ambas cosas se guardan juntas o ninguna.
  Future<void> registerSale({
    required Purchase purchase,
    required double quantity,
    required double sellPrice,
    required DateTime saleDate,
    required double saleCommission,
    String? refTicker,
    double? refBuyClose,
    double? refSellClose,
  }) {
    final purchaseId = purchase.id;
    if (purchaseId == null) {
      throw StateError('La compra no tiene id.');
    }

    final buyCommissionShare = purchase.quantity > 0
        ? purchase.commission * quantity / purchase.quantity
        : 0.0;

    final sale = Sale(
      purchaseId: purchaseId,
      ticker: purchase.ticker,
      market: purchase.market,
      assetType: purchase.assetType,
      currency: purchase.currency,
      brokerName: purchase.brokerName,
      quantity: quantity,
      buyPrice: purchase.pricePerShare,
      sellPrice: sellPrice,
      buyDate: purchase.purchaseDate,
      saleDate: saleDate,
      buyCommission: buyCommissionShare,
      saleCommission: saleCommission,
      createdAt: DateTime.now(),
      refTicker: refTicker,
      refBuyClose: refBuyClose,
      refSellClose: refSellClose,
    );

    final batch = _db.batch();
    batch.set(_sales.doc(), sale.toMap());
    batch.update(_purchases.doc(purchaseId), {
      'soldQuantity': FieldValue.increment(quantity),
    });
    return _commit(batch.commit());
  }

  /// Borra una venta y devuelve lo vendido a su compra (si la compra todavía
  /// existe), de modo que vuelve a figurar en el Home.
  Future<void> deleteSale(Sale sale) async {
    final saleId = sale.id;
    if (saleId == null) throw StateError('La venta no tiene id.');

    final batch = _db.batch();
    batch.delete(_sales.doc(saleId));

    if (sale.purchaseId.isNotEmpty) {
      final purchaseRef = _purchases.doc(sale.purchaseId);
      final exists = (await purchaseRef.get()).exists;
      if (exists) {
        batch.update(purchaseRef, {
          'soldQuantity': FieldValue.increment(-sale.quantity),
        });
      }
    }
    return _commit(batch.commit());
  }
}
