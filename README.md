# Mis Inversiones

App Android personal, hecha con Flutter, para seguir inversiones en acciones y CEDEARs del mercado argentino y de EE.UU. Muestra cuánto ganás o perdés en cada compra, en pesos y en dólares, y la compara contra una acción de referencia que elijas.

Es un proyecto de uso personal y de aprendizaje. **Solo informa: no ejecuta operaciones ni da recomendaciones de inversión.**

## Qué hace

- **Cuenta y seguridad**: ingreso con correo y contraseña (Firebase Auth), recuperación de contraseña y huella o rostro opcional. Cierra la sesión sola tras 20 minutos sin uso y pide identificarse cada vez que la app se abre desde cero.
- **Compras**: cada compra se registra por separado, identificada por su fecha. Se elige el broker (Bull Market, IOL, Cocos, o uno nuevo) y la comisión se calcula con una tabla editable: comisión %, derechos de mercado % e IVA.
- **Home**: la tenencia en tarjetas compactas. Las compras de la misma acción se agrupan y se despliegan para ver cada una. Muestra precio actual, cambio del día y total.
- **Pesos y dólares**: cada posición se ve en ambas monedas con el dólar oficial. Para los CEDEARs también se ve el rendimiento en su mercado original (precio dividido por el ratio).
- **Ventas**: totales o parciales, eligiendo de qué compra sale lo vendido. La pantalla Ventas agrupa por acción y muestra el resultado de cada una.
- **Comparación con una acción de referencia**: se elige una acción de EE.UU. y se enciende o apaga desde el Home. Cada compra se mide desde su propia fecha. Ejemplo: tu acción subió 50 % y la referencia 100 %, entonces la diferencia es de 50 puntos. Sin comisiones. Las ventas también se comparan, y el resultado se recalcula con la referencia que esté elegida en ese momento.
- **Corrección de errores**: se pueden borrar compras sin ventas y ventas, con confirmación.
- **Fines de semana y feriados**: si el mercado no operó, se muestra el último valor conocido.
- Tema claro y oscuro. Interfaz en español.

## Tecnología

- Flutter y Dart (Material 3). Solo Android.
- Firebase Authentication y Cloud Firestore. Los datos de cada usuario quedan bajo `users/{uid}/...`.
- `local_auth` y `flutter_secure_storage` para el ingreso con huella.
- Datos de mercado (todos gratuitos, con algo de demora):
  - Acciones de EE.UU.: Finnhub (necesita una clave gratuita), con Yahoo Finance como respaldo y para el historial.
  - Acciones y CEDEARs argentinos: la API pública de BYMA Data, con Yahoo Finance como respaldo.
  - Dólar oficial: dolarapi.com y ArgentinaDatos.

Varias de estas fuentes son públicas pero no oficiales: pueden cambiar o fallar sin aviso, y los precios pueden tener unos 20 minutos de demora.

## Cómo correrla

Necesitás Flutter instalado, un emulador o celular Android y tu propio proyecto de Firebase.

1. Cloná el repositorio e instalá los paquetes:
   ```
   flutter pub get
   ```
2. Creá un proyecto en [Firebase](https://console.firebase.google.com). Activá **Authentication → Correo electrónico/contraseña** y creá la base **Cloud Firestore**.
3. Generá la configuración de Firebase para Android:
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=android
   ```
   Esto crea `lib/firebase_options.dart` con los datos de tu proyecto.
4. Reglas de Firestore, para que cada usuario acceda solo a sus datos:
   ```
   rules_version = '2';
   service cloud.firestore {
     match /databases/{database}/documents {
       match /users/{userId}/{document=**} {
         allow read, write: if request.auth != null && request.auth.uid == userId;
       }
     }
   }
   ```
5. Creá `lib/core/api_keys.dart` con tu clave gratuita de [Finnhub](https://finnhub.io):
   ```dart
   const String kFinnhubApiKey = 'TU_CLAVE_ACA';
   ```
   Sin clave, la app usa Yahoo Finance para los precios de EE.UU.
6. Corré la app:
   ```
   flutter run
   ```

Usá un emulador con imagen **Google APIs** o **Google Play**, porque Firebase Auth lo necesita.

## Archivos que no se suben al repositorio

Cada persona genera los suyos. Agregalos al `.gitignore`:

```
lib/firebase_options.dart
lib/core/api_keys.dart
android/app/google-services.json
```

## Estructura

```
lib/
  main.dart            arranque, tema, idioma y vigilante de inactividad
  auth/                login, Firebase Auth, huella
  core/                configuración, tema, formatos, inactividad
  data/                acceso a Firestore (brokers, compras, ventas, ajustes)
  models/              Broker, Purchase, Sale, ajustes de comparación
  prices/              proveedores de precios y dólar, caché, comparación
  screens/             Home, detalle de compra, registrar, vender, Ventas
  shell/               menú hamburguesa
  widgets/             componentes reutilizables
```

## Cómo se calcula la comparación

- Tu rendimiento: precio actual (o de venta) contra el precio de compra.
- Rendimiento de la referencia: su precio actual (o el de la fecha de venta) contra su **cierre del día de tu compra**.
- Diferencia: tu rendimiento menos el de la referencia, en puntos porcentuales.
- Los porcentajes se calculan en la moneda de cada activo, sin convertir, y no incluyen comisiones.
- Una compra hecha hoy empieza a compararse al día siguiente, cuando hay un cierre contra el cual medir.
- Si la acción es la propia referencia, no se compara.

## Limitaciones

- Solo Android.
- La referencia es siempre una acción de EE.UU.
- Todavía no se pueden editar compras ni ventas; se borran y se cargan de nuevo.
- Los datos dependen de servicios gratuitos que pueden fallar.

## Aviso

Es un proyecto personal con fines informativos y educativos. Los precios y cálculos pueden contener errores o demoras, y nada de lo que muestra es asesoramiento financiero.