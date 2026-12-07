# SAMBA

O Sistema de Avaliação de Movimento e Biomecânica Aplicada (SAMBA) é um projeto universitário de aquisição e análise de força, com célula de carga, ESP32-S3 e aplicativo Flutter para Android.

## Organização

- `app/`: aplicativo Flutter e testes.
- `docs/`: arquitetura, protocolo BLE v2 e métricas.
- `firmware/`: firmware do ESP32-S3, testes de bancada e ferramentas de teste no PC e no celular ([detalhes](firmware/README.md)).
- `Documentação Eletrônica/`: datasheets dos componentes, o esquemático da placa PIT_SAMBA_v2 e a lista de materiais.
- `data/raw/` e `data/processed/`: pastas locais para coletas, fora do controle de versão; as coletas de referência do app ficam em `app/test/dados_reais/`.

## Execução e validação

É necessário ter Flutter instalado com Dart compatível com `^3.13.5`, conforme `app/pubspec.yaml`.

```sh
cd app
flutter pub get
flutter run
```

As verificações do aplicativo são executadas em `app/`:

```sh
dart format .
flutter analyze
flutter test
```

As mesmas verificações rodam automaticamente em todo pull request e em todo push na `main`.

Os testes da fonte simulada usam temporizadores reais, então o momento de cada entrega pode variar um pouco.

## Documentação técnica

- [Aplicativo](app/README.md)
- [Arquitetura](docs/architecture.md)
- [Protocolo BLE v2](docs/protocolo_ble_v2.md)
- [Métricas de força](docs/metrics.md)
