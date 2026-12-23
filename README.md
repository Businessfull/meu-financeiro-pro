# Descomplica

**Seu dinheiro sem drama.**

Aplicativo de controle financeiro pessoal, com armazenamento local e foco em uma experiência simples, confiável e profissional.

## Segurança e distribuição

- Dados financeiros mantidos localmente no aparelho; não há sincronização em nuvem.
- O PIN protege a interface, mas não criptografa o banco de dados. Não armazenar segredos ou dados altamente sensíveis até que a criptografia em repouso seja implementada e auditada.
- Backups exportados podem conter dados financeiros em texto legível. Guarde-os em local privado e protegido.
- Builds de distribuição devem ser assinadas com uma chave de lançamento permanente, guardada fora do repositório.

### Configuração da assinatura Android

Cadastre estes GitHub Actions Secrets no repositório antes de gerar uma versão de distribuição:

- `ANDROID_KEYSTORE_BASE64`: arquivo JKS/keystore codificado em Base64.
- `ANDROID_KEYSTORE_PASSWORD`: senha do keystore.
- `ANDROID_KEY_ALIAS`: alias da chave.
- `ANDROID_KEY_PASSWORD`: senha da chave.

A chave privada nunca deve ser commitada no GitHub nem compartilhada no chat. Sem os quatro secrets, a automação gera somente um APK de teste não assinado para distribuição; ele não deve ser tratado como versão oficial.

## Funcionalidades

- Cadastro de entradas e despesas, com situação e categoria.
- Metas financeiras.
- Visão mensal e análises de gastos.
- Registro de data e hora no horário de Brasília.
- Exportação e restauração de backup.
- Bloqueio de interface por PIN.

## Qualidade

A cada alteração na branch `principal`, o GitHub Actions instala as dependências, executa análise estática e testes e gera APK ARM64 e AAB. A aprovação da compilação não substitui testes em aparelhos reais nem auditoria de segurança.

## Desenvolvimento

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```
