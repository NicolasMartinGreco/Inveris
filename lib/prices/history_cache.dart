import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'http_json.dart';

/// Guarda valores históricos que no cambian (cierre de un día pasado, dólar
/// de un día pasado) para consultarlos a la fuente una sola vez.
///
/// Queda en Firestore: users/{uid}/priceCache/{clave}. Así, si una fuente no
/// oficial cambia o cae, lo ya guardado sigue funcionando.
class HistoryCache {
  HistoryCache._();

  static final HistoryCache instance = HistoryCache._();

  final Map<String, double> _memory = {};

  CollectionReference<Map<String, dynamic>>? get _collection {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('priceCache');
  }

  Future<double> getOrFetch(String key, Future<double> Function() fetch) async {
    final inMemory = _memory[key];
    if (inMemory != null) return inMemory;

    final collection = _collection;

    if (collection != null) {
      try {
        final doc = await collection.doc(key).get();
        final stored = numFrom(doc.data()?['value']);
        if (stored != null && stored > 0) {
          _memory[key] = stored;
          return stored;
        }
      } catch (_) {
        // Sin copia local ni conexión: se consulta la fuente.
      }
    }

    final value = await fetch();
    _memory[key] = value;

    // Sin esperar la confirmación del servidor (sin internet no llega).
    collection
        ?.doc(key)
        .set({'value': value, 'fetchedAt': Timestamp.now()})
        .catchError((_) {});

    return value;
  }

  /// Se llama al cerrar sesión: la copia en memoria es de ese usuario.
  void clearMemory() => _memory.clear();
}
