
///
/// 
/// Clave gratuita de Finnhub (precio actual de acciones de EE.UU.).
///
/// Cómo conseguirla: entrá a https://finnhub.io, creá una cuenta gratis y
/// copiá tu "API key" desde el Dashboard. Pegala acá entre las comillas.
///
/// Es una app personal, así que la clave va en el código. Si algún día
/// compartís el instalador (.apk) con otras personas, ellas podrían extraerla:
/// con la cuenta gratuita el riesgo es bajo, pero conviene saberlo.
///
/// Si la dejás vacía, la app usa Yahoo para el precio actual de EE.UU.
const String kFinnhubApiKey = String.fromEnvironment(
  'API_KEY_FINHUB');