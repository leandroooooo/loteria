# Bolão da Sorte — Mega-Sena

Aplicação web para organizar a votação de dezenas de um bolão entre até 15 participantes.

## Funcionalidades

- Cada participante informa o nome e escolhe exatamente 9 dezenas distintas, de 01 a 60.
- Limite de 15 participantes e uma participação por nome (normalizado).
- Votação e apuração compartilhadas usando Supabase.
- Painel público com total de participantes, frequência das dezenas e ranking.
- Resultado provisório até completar 15 votos.
- Empates na linha de corte ficam pendentes de decisão administrativa registrada; não há desempate automático.
- Compartilhamento do resultado pelo WhatsApp.

## Tecnologias

- Front-end estático, publicável no GitHub Pages.
- Supabase para persistência e operações seguras no banco.
- A chave publishable do Supabase pode ser usada no navegador com políticas RLS corretamente configuradas. Nunca exponha chaves secretas ou service_role no front-end.

## Aviso

A votação organiza as preferências do grupo. Ela não prevê, não aumenta as chances e não garante prêmio na loteria.
