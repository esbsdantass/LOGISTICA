# Rota Express — Gestão Multiempresas (SaaS)

> ⚡ **Pronto para produção.** Vai rodar com um **projeto Supabase novo** e um **repositório novo** no GitHub.
> Siga o **[PUBLICAR.md](PUBLICAR.md)** — guia passo a passo do zero ao site no ar (20 min).

Evolução do projeto [ROTA EXPRESS](https://github.com/esbsdantass/ROTA-EXPRESS) para um modelo **multiempresas com entregadores**:

- 👑 **Super Admin** — cria empresas, administradores, motoboys, acompanha todas as rotas da plataforma e pode suspender empresas.
- 🏢 **Admin de empresa** — gerencia apenas as rotas e pedidos da própria empresa e cadastra os motoboys dela (isolamento garantido por RLS no Supabase).
- 🏍 **Motoboy (entregador)** — cadastrado com **CPF + senha** pela empresa. Entra no sistema pelo celular, vê **apenas as rotas atribuídas a ele** e atualiza o status de cada entrega (Entregue / Não localizado) com **atualização em tempo real** para o admin e para o cliente acompanhando.
- 🔗 **Acompanhamento público** em tempo real por link (`#acompanhar/ID`), mantido do projeto original.
- 🏍 **Rotas por entregador** — novo campo de motoboy em cada rota.

## O que mudou em relação ao ROTA EXPRESS original

| Área | Original | Esta versão |
|---|---|---|
| Perfis | 1 administrador global | `super_admin` + `admin` por empresa + `motoboy` |
| Empresas | — | Tabela `companies` (ativar/suspender) |
| Contas de admin | criadas manualmente no painel Auth | criadas pelo Super Admin dentro do app (Edge Function segura) |
| Motoboys | — | cadastrados pela empresa com **CPF + senha**; login próprio |
| Rotas | de todos, sem dono | vinculadas a `company_id` **e a um motoboy** (`motoboy_id`) |
| Status das entregas | admin atualizava | o **motoboy atualiza do celular** (tempo real); admin também continua podendo |
| Login | CPF/celular | igual, com bloqueio de empresa suspensa |
| Acompanhamento público | igual | igual + nome da empresa e entregador |

## Arquivos

```
index.html                              → aplicação completa (single-file, produção)
PUBLICAR.md                             → guia passo a passo de publicação
supabase-setup.sql                      → tabelas, RLS, funções e Realtime
supabase/functions/admin-users/index.ts → Edge Function p/ criar/excluir contas e redefinir senha
assets/rota-express-logo.png            → logo original
.github/workflows/pages.yml             → publicação automática no GitHub Pages
```

## 1) Configurar o Supabase

1. Crie um projeto em [supabase.com](https://supabase.com) (região **São Paulo** recomendada).
2. Abra **SQL Editor** e execute `supabase-setup.sql`.
3. Em **Authentication → Users → Add user**, crie o usuário do **super admin**:
   - E-mail (pode ser fictício, ex.: `admin@rotaexpress.app`)
   - Senha
   - Marque **Auto Confirm User**
4. Copie o **UUID** do usuário criado e rode no SQL Editor (troque os valores):

```sql
insert into public.admin_profiles (id, email, name, cpf, phone, role, company_id)
values (
  'UUID-DO-SUPER-ADMIN',
  'admin@rotaexpress.app',
  'Super Administrador',
  '12345678909',   -- CPF só dígitos
  '82999999999',   -- celular com DDD, só dígitos
  'super_admin',
  null
);
```

> A partir daí, **todas as empresas e administradores são criados dentro do próprio sistema** pelo Super Admin. Não é mais preciso criar usuários manualmente no painel do Supabase.

## 2) Publicar a Edge Function (criação de admins)

As contas de administrador são criadas no servidor, com a `service_role key` — o navegador nunca a vê.

Com o [Supabase CLI](https://supabase.com/docs/guides/cli):

```bash
supabase login
supabase link --project-ref SEU_PROJECT_REF
supabase functions deploy admin-users
```

A função valida sozinha o token do usuário e **só executa se quem chamou for `super_admin`**. Não é preciso configurar secrets: `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY` são injetadas automaticamente.

## 3) Conectar o site

No início do `<script>` do `index.html`, substitua os placeholders pelas credenciais do **seu projeto novo**:

```js
const SUPABASE_URL = 'https://SEU-PROJETO.supabase.co';     // Project Settings → Data API
const SUPABASE_ANON_KEY = 'SUA-CHAVE-PUBLICA-ANON';          // Project Settings → API Keys (publishable/anon)
```

Aceita os dois formatos de chave pública: `sb_publishable_...` (novo) e `eyJhbGciOi...` (legado).
Use **somente** a chave pública — nunca a `secret`/`service_role`.

## 4) Publicar no GitHub Pages

O repositório inclui `.github/workflows/pages.yml`:

1. Envie os arquivos para um repositório **novo** no GitHub (branch `main`).
2. Em **Settings → Pages**, escolha **GitHub Actions** como fonte.
3. Aguarde o workflow **Deploy Rota Express SaaS to GitHub Pages** concluir.
4. Em **Authentication → URL Configuration** do Supabase, cadastre a **Site URL** e **Redirect URLs** com o novo endereço.

## Fluxo de uso

1. **Super Admin entra** com CPF/celular e senha.
2. Em **Empresas**, cria a empresa cliente (nome, CNPJ, contato).
3. Em **Administradores** (ou no botão “＋ Admin” da empresa), cria a conta do admin daquela empresa definindo e-mail, CPF/celular e senha.
4. **Admin da empresa entra** com CPF/celular + senha → vê só as rotas da sua empresa.
5. Em **Motoboys**, o admin (ou o Super Admin) cadastra o entregador com **CPF + senha**.
6. **Motoboy entra** com CPF + senha → vê **Minhas Entregas** com a “Próxima parada” em destaque.
7. Cria rotas, adiciona pedidos, **atribui o motoboy responsável** e compartilha o link público via WhatsApp.
8. O **motoboy atualiza cada entrega** (✓ Entregue / ✗ Não localizado) no celular — o progresso da rota, o painel do admin e a página pública `#acompanhar/ID` são atualizados **em tempo real**.

## Segurança

- RLS em todas as tabelas: admin só lê/escreve dados da própria empresa; super admin acessa tudo.
- **Motoboy só atualiza pedidos/rotas atribuídos a ele** (`motoboy_id = auth.uid()`) e da empresa ativa — as políticas de admin exigem `not is_motoboy()`, então o motoboy não herda os poderes do admin.
- Trigger impede que um admin altere o próprio papel (`role`) ou empresa.
- Empresa **suspensa** bloqueia login e escrita dos admins e motoboys dela (política RLS + verificação no login).
- A Edge Function `admin-users` valida o chamador: super admin gerencia todos; admin de empresa só cria/exclui/redefine **motoboys da própria empresa**; contas de super admin nunca são excluídas por ali.
- Leitura pública existe apenas para `routes` e `orders` (necessária ao link de acompanhamento).
- A `lookup_admin_login` resolve CPF/celular → e-mail sem expor a tabela de perfis.

## Roteiro rápido para testar o fluxo do motoboy

1. Super Admin → **Empresas** → escolha uma empresa → **Rotas** → abra uma rota.
2. No card **🏍 Motoboy responsável**, selecione o entregador.
3. Saia e entre com o **CPF + senha do motoboy**.
4. Em **Minhas Entregas**, abra a rota e toque em **✓ Entregue** ou **✗ Não localizado**.
5. A próxima parada sobe automaticamente, o progresso avança e o link público reflete a mudança na hora.

## Checklist de publicação (produção)

O `index.html` já vem com a URL e a chave pública do projeto Supabase preenchidas.
📘 O passo a passo detalhado (com solução de problemas) está em **[PUBLICAR.md](PUBLICAR.md)**. Resumo:

1. **Rodar o SQL**: Supabase → **SQL Editor** → execute o `supabase-setup.sql` completo (cria `companies`, `motoboy_id`, funções e políticas RLS).
2. **Criar o super admin**: em **Authentication → Users → Add user** (marque *Auto Confirm User*) e insira o perfil com `role = 'super_admin'` (INSERT pronto no fim do SQL).
3. **Publicar a Edge Function**: `supabase functions deploy admin-users`.
4. **URLs de retorno**: em **Authentication → URL Configuration**, defina a **Site URL** e **Redirect URLs** com o endereço do GitHub Pages.
5. **Publicar o site**: envie o projeto ao GitHub e ative **Settings → Pages → GitHub Actions**.
6. Depois disso, empresas, administradores e motoboys são criados **dentro do sistema** — nada mais precisa ser feito no painel do Supabase.
