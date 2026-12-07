import 'package:flutter/services.dart';

/// Solo dígitos, punto y coma (sin separador de miles).
final List<TextInputFormatter> kDecimalInput = [
  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
];
