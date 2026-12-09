# 🚀 Guia de Publicação — Rota Express SaaS

**Cenário:** projeto **Supabase novo** + repositório **novo** no GitHub.
Tempo estimado: **20 minutos**. Siga na ordem.

---

## Visão geral do que vamos fazer

```
1. Criar projeto no Supabase          → pegar URL + chave pública
2. Rodar o SQL (cria as tabelas)      → banco pronto
3. Criar o usuário Super Admin        → seu acesso
4. Publicar a Edge Function           → criação de contas no sistema
5. Colar as chaves no index.html      → app conectado
6. Criar repositório e publicar       → site no ar
```

---

## Passo 1 — Criar o projeto no Supabase

1. Acesse [supabase.com/dashboard](https://supabase.com/dashboard) e clique em **New project**
2. Preencha:
   - **Name:** `rota-express` (ou o nome que preferir)
   - **Database Password:** crie uma senha forte e **guarde** (não usamos no dia a dia, mas é bom ter)
   - **Region:** `South America (São Paulo)` — menor latência
3. Clique em **Create new project** e aguarde ~2 minutos a criação terminar
4. Agora copie as duas credenciais (vamos usar no Passo 5):
   - **Project URL:** menu **Project Settings → Data API** → campo **Project URL** → algo como `https://abcdefghij.supabase.co`
   - **Publishable key:** menu **Project Settings → API Keys** → aba **Publishable / anon** → copie a chave
     - `sb_publishable_...` (formato novo) ou `eyJhbGciOi...` (formato legado)
     - ⚠️ **Nunca** copie a `secret`/`service_role` — essa é privada e não pode ir para o site

> 📝 Anote as duas credenciais num bloco de notas. Você vai colá-las no Passo 5.

---

## Passo 2 — Criar as tabelas (rodar o SQL)

1. No painel do Supabase novo, abra **SQL Editor** (menu lateral)
2. Clique em **New query**
3. Abra o arquivo **`supabase-setup.sql`** deste projeto no seu computador
4. Copie **todo** o conteúdo do arquivo e cole no editor
5. Clique em **Run** (ou `Ctrl+Enter`)

> ✅ Pode rodar mais de uma vez sem problema — o SQL é idempotente.
> Ele cria: tabelas `companies`, `admin_profiles`, `routes`, `orders`, as funções de segurança `is_super_admin()`, `is_motoboy()` etc., 18 políticas RLS e habilita o Realtime.

**Como saber que funcionou:** no menu **Table Editor** aparecem as 4 tabelas.

---

## Passo 3 — Criar sua conta de Super Admin

Ainda no painel do Supabase:

1. Vá em **Authentication → Users → Add user → Create new user**
   - **Email:** ex. `admin@rotaexpress.app`
     *(pode ser um e-mail fictício — ele não recebe nada, serve só como login interno)*
   - **Password:** sua senha (mínimo 8 caracteres)
   - ✅ Marque **Auto Confirm User?**
2. Clique em **Create user**
3. Na lista de usuários, clique no que você acabou de criar e **copie o UUID** (aparece no painel lateral, formato `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`)
4. Volte ao **SQL Editor → New query**, cole e execute — trocando **UUID**, **seu nome**, **seu CPF** e **seu celular**:

```sql
insert into public.admin_profiles (id, email, name, cpf, phone, role, company_id)
values (
  'COLE-O-UUID-AQUI',
  'admin@rotaexpress.app',   -- o MESMO e-mail do passo 1
  'Seu Nome Completo',       -- seu nome
  '12345678909',             -- seu CPF (só números, sem pontos)
  '82999999999',             -- seu celular com DDD (só números)
  'super_admin',
  null
);
```

> 💡 Daqui pra frente você **não precisa mais** mexer no painel do Supabase: empresas, administradores e motoboys são criados dentro do sistema.

---

## Passo 4 — Publicar a Edge Function

A função `admin-users` é quem cria as contas de admin e motoboy com segurança
(a chave de serviço fica no servidor — nunca chega ao navegador).

No terminal do seu computador, dentro da pasta do projeto:

```bash
# instalar o Supabase CLI (só na primeira vez)
npm install -g supabase

# entrar na sua conta
supabase login

# conectar no projeto novo
# (o project-ref é o código que aparece na URL: https://supabase.com/dashboard/project/SEU-REF)
supabase link --project-ref SEU-PROJECT-REF

# publicar a função
supabase functions deploy admin-users
```

> ✅ Não precisa configurar secrets: o Supabase injeta automaticamente
> `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY`.

**Como saber que funcionou:** em **Edge Functions** no painel, `admin-users` aparece como **Active**.

---

## Passo 5 — Colar as credenciais no `index.html`

1. Abra o `index.html` num editor de texto
2. Nas primeiras linhas do `<script>`, procure:

```js
const SUPABASE_URL = 'https://SEU-PROJETO.supabase.co';        // ← SUBSTITUA
const SUPABASE_ANON_KEY = 'SUA-CHAVE-PUBLICA-ANON';           // ← SUBSTITUA
```

3. Substitua pelos valores do Passo 1:

```js
const SUPABASE_URL = 'https://abcdefghij.supabase.co';
const SUPABASE_ANON_KEY = 'sb_publishable_...';   // ou eyJhbGciOi...
```

4. Salve o arquivo.

**Como testar antes de publicar:** abra o `index.html` no navegador (duplo clique).
Se a tela de login aparecer **sem** a mensagem *"Sistema indisponível"*, está conectado.
Depois de publicar você fará o teste final com CPF + senha.

---

## Passo 6 — Criar o repositório novo no GitHub

1. Acesse [github.com/new](https://github.com/new)
2. **Repository name:** `rota-express-saas` (ou o que preferir)
3. **Public** ✅ (necessário para o GitHub Pages grátis)
4. **Não** marque "Add a README" (vamos enviar os nossos)
5. Clique em **Create repository**

No terminal, dentro da pasta `rota-express-saas`:

```bash
git init
git add .
git commit -m "Rota Express SaaS — multiempresas com motoboys"
git branch -M main
git remote add origin https://github.com/SEU-USUARIO/rota-express-saas.git
git push -u origin main
```

### Ativar o GitHub Pages

1. No repositório recém-criado: **Settings → Pages**
2. Em **Source**, selecione **GitHub Actions**
3. Abra a aba **Actions** e aguarde o workflow **Deploy Rota Express SaaS to GitHub Pages** ficar verde ✅
4. O endereço do site aparece em **Settings → Pages**, tipo:
   ```
   https://SEU-USUARIO.github.io/rota-express-saas/
   ```

---

## Passo 7 — Configurar as URLs de login (importante!)

Esse passo faz funcionar o login no endereço publicado e a recuperação de senha.

1. No Supabase: **Authentication → URL Configuration**
2. **Site URL:**
   ```
   https://SEU-USUARIO.github.io/rota-express-saas/
   ```
3. **Redirect URLs → Add URL:**
   ```
   https://SEU-USUARIO.github.io/rota-express-saas/**
   ```
4. **Save**

---

## 🎉 Teste final — do zero ao motoboy entregando

No site publicado:

1. **Login como Super Admin** → CPF (ou celular) + senha do Passo 3
2. **Empresas → ＋ Nova empresa** → cadastre um cliente (nome, CNPJ, contato)
3. **Administradores → ＋ Novo administrador** → escolha a empresa, defina CPF/celular + senha
4. **Saia** e entre com o **CPF + senha do admin da empresa**
   → ele vê só os dados da empresa dele ✔
5. **Motoboys → ＋ Novo motoboy** → cadastre um entregador com **CPF + senha**
6. **Minhas Rotas → ＋ Criar Nova Rota** → selecione o **motoboy responsável**, crie a rota e adicione pedidos
7. **↗ Compartilhar rota** → mande o link pro WhatsApp (cliente acompanha em tempo real)
8. **Saia** e entre com o **CPF + senha do motoboy**
   → ele vê **Minhas Entregas** com a próxima parada
   → toca em **✓ Entregue** → o painel do admin e o link público atualizam na hora ⚡

---

## Problemas comuns

| Sintoma | Causa | Solução |
|---|---|---|
| Tela de login com "Sistema indisponível" | Chaves não coladas | Refazer Passo 5 e conferir se não sobrou `SEU-PROJETO` |
| "Não foi possível consultar o login..." | SQL não rodado ou rodou com erro | Rodar o `supabase-setup.sql` no projeto **novo** (Passo 2) |
| "Usuário não encontrado para este CPF/celular" | Perfil do super admin não inserido | Refazer o INSERT do Passo 3 |
| "verifique se a Edge Function admin-users foi publicada" | Função ausente | `supabase link` no projeto certo + `supabase functions deploy admin-users` |
| Ao criar conta: "Já existe uma conta com este e-mail" | E-mail repetido | Escolha outro e-mail (motoboy pode deixar em branco — usa CPF) |
| Link de recuperação de senha abre em branco | URL Configuration errada | Refazer Passo 7 |
| Motoboy não vê a rota | Rota sem motoboy atribuído | Abrir a rota → card **🏍 Motoboy responsável** → selecionar |
| Página não atualiza sozinha | Realtime desligado | O SQL habilita; confira em **Database → Replication** se `routes` e `orders` estão na publicação `supabase_realtime` |
| Workflow do Pages falha | Pages não configurado como GitHub Actions | Passo 6, item "Ativar o GitHub Pages" |

---

## Segurança — o que já vem protegido

- ✅ Só a chave **publishable/anon** vai para o site (pública por natureza)
- ✅ `service_role` existe apenas dentro da Edge Function, no servidor
- ✅ RLS em todas as tabelas: uma empresa **não consegue** ver dados de outra
- ✅ Motoboy só altera entregas atribuídas a **ele** (políticas exigem `motoboy_id = auth.uid()`)
- ✅ Trigger impede auto-promoção de papel ou troca de empresa
- ✅ Empresa suspensa bloqueia login e escrita de admins e motoboys
- ✅ A Edge Function valida quem chama: admin de empresa só gerencia motoboys **da própria empresa**

---

## Resumo dos arquivos

```
index.html                              → app completo (1 arquivo) — colar chaves no Passo 5
supabase-setup.sql                      → rodar no projeto NOVO (Passo 2)
supabase/functions/admin-users/index.ts → publicar via CLI (Passo 4)
PUBLICAR.md                             → este guia
README.md                               → visão técnica do projeto
.github/workflows/pages.yml             → deploy automático no GitHub Pages
assets/rota-express-logo.png            → logo
```
