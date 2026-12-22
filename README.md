# Meu Financeiro PRO

Aplicativo Flutter de controle financeiro pessoal, com armazenamento local e foco em uma experiência simples, confiável e profissional.

## Objetivo do projeto

Construir um produto pronto para distribuição pública, com qualidade de interface, estabilidade, proteção de dados e atualização contínua. O desenvolvimento e os testes automatizados serão feitos sem custo usando GitHub e GitHub Actions; a publicação na Google Play ficará para quando houver orçamento.

## Funcionalidades atuais

- Cadastro de entradas e despesas, com situação e categoria.
- Metas financeiras.
- Visão mensal e análises de gastos.
- Registro da data e hora de criação dos lançamentos no horário de Brasília.
- Exportação e restauração de backup em arquivo.
- Bloqueio de interface por PIN.

## Qualidade e distribuição

A cada alteração na branch `principal`, o GitHub Actions executa:

1. Instalação das dependências Flutter.
2. Análise estática do código.
3. Testes automatizados.
4. Geração de APK ARM64 para testes.
5. Geração de Android App Bundle (AAB), formato usado na publicação pela Google Play.

Os arquivos gerados ficam disponíveis na seção **Actions → execução mais recente → Artifacts**.

## Próximas etapas

- [ ] Criar e manter uma identidade Android fixa e uma assinatura de lançamento permanente.
- [ ] Ampliar testes de regras financeiras, banco de dados, backup e navegação.
- [ ] Revisar segurança do armazenamento local e proteção de dados.
- [ ] Melhorar acessibilidade, desempenho e experiência em diferentes tamanhos de tela.
- [ ] Preparar política de privacidade, ficha da loja e materiais de divulgação.
- [ ] Publicar na Google Play quando houver conta e orçamento.

## Segurança: estado atual

Os dados financeiros são armazenados localmente no aparelho. O PIN atual protege a entrada na interface, mas não equivale à criptografia do banco de dados. Até a revisão e implementação de proteções adicionais, não se deve anunciar o aplicativo como armazenamento financeiro criptografado ou serviço de nuvem.

## Desenvolvimento

Projeto Flutter. Para executar localmente:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```
