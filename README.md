# tatagiba-backup

Robôs de backup do Tatagiba. Este repositório é público só para usar os minutos grátis do GitHub Actions.
Não há dados aqui: o backup vai criptografado (GPG AES256) direto para o Google Drive, e as senhas ficam nos
*secrets* do repositório.

- `backup` (todo dia, 03:00 em Brasília): `pg_dump` do schema `app` com um usuário só de leitura, criptografa
  e envia para o Drive. Mantém as 7 cópias mais novas.
- `restore-check` (todo domingo, 04:00 em Brasília): baixa o backup mais novo, abre com a senha, restaura num
  banco descartável, confere as tabelas e falha se o backup tiver mais de 2 dias.
- `keepalive` (dia 1 de cada mês): atualiza `.keepalive` para o GitHub não pausar os agendamentos.

Os registros mostram só "ok" ou "falhou". O passo a passo de restauração fica em `docs/manutencao.md` no
repositório do Tatagiba.
