import 'package:flutter/material.dart';

import 'app_colors.dart';

enum EstadoAlvo { abaixo, atingido }

EstadoAlvo estadoDoAlvo(double? forcaN, double? alvoN) {
  if (forcaN == null || alvoN == null || alvoN <= 0) return EstadoAlvo.abaixo;
  return forcaN >= alvoN ? EstadoAlvo.atingido : EstadoAlvo.abaixo;
}

extension AparenciaEstadoAlvo on EstadoAlvo {
  Color get corCurva => switch (this) {
    EstadoAlvo.abaixo => AppColors.branco,
    EstadoAlvo.atingido => AppColors.verdeLimao,
  };

  Color get corLinhaAlvo => switch (this) {
    EstadoAlvo.abaixo => AppColors.verdeAgua,
    EstadoAlvo.atingido => AppColors.verdeLimao,
  };

  String? get rotuloSelo => switch (this) {
    EstadoAlvo.abaixo => null,
    EstadoAlvo.atingido => 'Atingido',
  };
}
