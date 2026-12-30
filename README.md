# Bolão da Sorte — Mega-Sena

Aplicação web para organizar a votação de dezenas de um bolão entre até 15 participantes.

## Publicação

1. No Supabase, abra o SQL Editor do projeto e execute todo o conteúdo de `supabase/schema.sql`.
2. No GitHub, abra Settings → Pages e publique a branch `main`, pasta `/ (root)`.
3. Acesse a URL do GitHub Pages após a publicação.

O front-end já aponta para o projeto Supabase informado e usa somente a chave publishable. Não coloque chaves secretas ou `service_role` no navegador.

## Preparar o administrador para desempate

1. No Supabase Authentication, crie um usuário para o administrador (e-mail e senha).
2. Copie o UUID desse usuário em Authentication → Users.
3. Depois de executar o schema, execute no SQL Editor, substituindo o UUID:

```sql
insert into public.admin_users(user_id)
values ('UUID-DO-USUARIO-AQUI');
```

O administrador entra pela seção “Administração de empate” no site. A função no banco valida o usuário autenticado e registra quem decidiu e quando.

## Regras

- Até 15 participantes; cada nome normalizado pode votar uma única vez.
- Cada voto contém exatamente 9 dezenas distintas de 01 a 60.
- O resultado é provisório até completar 15 votos.
- Se houver empate na nona posição, não há desempate automático: o administrador autorizado registra as 9 dezenas finais.
- A apuração pública mostra apenas frequências, não os nomes nem as escolhas individuais.

## Atenção

A votação organiza as preferências do grupo. Não prevê resultados, não aumenta as chances e não garante prêmio na loteria.
