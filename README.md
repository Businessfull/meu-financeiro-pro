# Bolso Zen

**Organize a grana. Relaxe a cabeça.**

Controle financeiro pessoal simples, com dados armazenados localmente no aparelho.

## Segurança atual e limites

- O hash do PIN é guardado no armazenamento seguro do Android (Android Keystore via plugin de armazenamento seguro); a migração do hash antigo é feita na primeira abertura após a atualização.
- O PIN bloqueia a interface, mas não criptografa o banco SQLite. Quem tiver acesso técnico ao aparelho desbloqueado ou aos arquivos do app poderá potencialmente acessar os dados. Criptografia do banco é uma etapa separada, ainda não habilitada.
- Os arquivos de backup contêm dados financeiros em formato legível. Não os envie em grupos nem os deixe em pastas públicas.
- Não há sincronização em nuvem nem transmissão de dados financeiros pelo app.
- Não compartilhe seu PIN. Use bloqueio de tela forte no Android e mantenha o sistema atualizado.

## Assinatura Android

Para uma versão oficial distribuível, configure uma chave de assinatura permanente e os seguintes GitHub Actions Secrets:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

A chave privada não pode ficar no repositório. Sem esses secrets, o workflow usa a assinatura debug temporária e o APK é apenas para teste; não é uma atualização oficial confiável para usuários existentes. A compilação aprovada não equivale a auditoria de segurança nem a teste em aparelhos reais.

## Verificações

```bash
flutter pub get
flutter analyze
flutter test
```
