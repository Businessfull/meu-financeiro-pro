# Bolso Zen

**Organize a grana. Relaxe a cabeça.**

Controle financeiro pessoal com armazenamento local no aparelho.

## Proteção de dados

- O banco financeiro usa SQLCipher (AES-256) e uma chave aleatória mantida no Android Keystore por meio do armazenamento seguro.
- Na primeira abertura após a atualização, o banco SQLite antigo é copiado para um banco SQLCipher temporário. A migração confere a quantidade de registros e a integridade antes de substituir o arquivo original. O arquivo antigo só é removido depois que o banco criptografado abre corretamente.
- O saldo inicial, antes mantido em preferências, é migrado para uma tabela dentro do banco criptografado.
- Consultas de lançamentos contam com índices SQL em data/ID, tipo/situação/data e categoria/tipo; os índices são criados de forma idempotente ao abrir o banco, sem apagar ou recriar dados existentes.
- O fluxo atual de backup JSON trabalha em memória e limita simetricamente a exportação e a importação a 50 MB de conteúdo. O app rejeita a exportação acima desse limite para não gerar um arquivo que depois não consiga restaurar. Backups maiores exigem uma futura implementação de exportação/importação em fluxo (streaming) ou por blocos.
- Backups novos usam AES-256-GCM com autenticação e chave derivada da senha por PBKDF2-HMAC-SHA256 (600.000 iterações). A senha não é salva no backup; guarde-a em local seguro. Sem ela, o arquivo não pode ser recuperado.
- Backups JSON antigos sem criptografia continuam aceitos para importação de legado, mediante confirmação explícita. Novos backups são sempre criptografados.
- O backup automático do Android é desativado para evitar restaurar o banco criptografado sem a chave correspondente do Keystore.
- Não há sincronização em nuvem nem transmissão automática dos dados financeiros.

## Assinatura Android de produção

O workflow usa uma chave de assinatura permanente quando os quatro GitHub Actions Secrets abaixo estão configurados:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

A chave privada não deve ser enviada por chat nem commitada no repositório. Sem os quatro secrets, a compilação continua sendo apenas de teste e não é uma versão oficial de atualização. Guarde uma cópia segura do keystore: perder a chave pode impedir atualizações futuras com o mesmo identificador de aplicativo.

## Verificações automatizadas

```bash
flutter pub get
flutter analyze
flutter test
```

Os testes automatizados não substituem a validação em aparelho físico: instalação limpa, atualização sobre a versão anterior, migração de dados e restauração de backup.
