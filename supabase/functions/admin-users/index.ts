// ============================================================
// ROTA EXPRESS SaaS — Edge Function: admin-users
// Cria, exclui e redefine senha de administradores E motoboys com segurança.
// Somente o SUPER ADMIN (ou o admin da própria empresa, para motoboys)
// pode chamar esta função.
//
// Deploy (no seu computador, com o Supabase CLI):
//   supabase functions deploy admin-users
//
// Variáveis necessárias (injetadas automaticamente pelo Supabase):
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY
// ============================================================
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS'
};

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json' }
  });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: CORS_HEADERS });
  if (req.method !== 'POST') return json({ error: 'Método não permitido.' }, 405);

  const SUPABASE_URL = Deno.env.get('SUPABASE_URL');
  const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY');
  if (!SUPABASE_URL || !SERVICE_KEY || !ANON_KEY) {
    return json({ error: 'Variáveis de ambiente do Supabase ausentes.' }, 500);
  }

  // 1) Valida o token do usuário logado e confirma que é SUPER ADMIN.
  const authHeader = req.headers.get('Authorization') || '';
  const token = authHeader.replace(/^Bearer\s+/i, '');
  if (!token) return json({ error: 'Não autenticado.' }, 401);

  const userClient = createClient(SUPABASE_URL, ANON_KEY, {
    global: { headers: { Authorization: `Bearer ${token}` } }
  });
  const { data: userData, error: userErr } = await userClient.auth.getUser(token);
  if (userErr || !userData?.user) return json({ error: 'Sessão inválida.' }, 401);

  const admin = createClient(SUPABASE_URL, SERVICE_KEY);
  const { data: profile, error: profErr } = await admin
    .from('admin_profiles')
    .select('role,company_id')
    .eq('id', userData.user.id)
    .maybeSingle();
  if (profErr) return json({ error: 'Falha ao verificar permissões: ' + profErr.message }, 500);

  const callerRole = profile?.role;
  const callerCompany = profile?.company_id || null;
  if (!['super_admin', 'admin'].includes(callerRole)) {
    return json({ error: 'Sem permissão para gerenciar contas.' }, 403);
  }
  const isSuperAdmin = callerRole === 'super_admin';

  // 2) Executa a ação pedida.
  let body;
  try { body = await req.json(); }
  catch { return json({ error: 'Corpo da requisição inválido.' }, 400); }

  const action = body.action;

  try {
    // ---------- CRIAR ADMINISTRADOR OU MOTOBOY ----------
    if (action === 'create') {
      const role = body.role === 'motoboy' ? 'motoboy' : 'admin';
      const name = String(body.name || '').trim();
      let email = String(body.email || '').trim().toLowerCase();
      const cpf = String(body.cpf || '').replace(/\D/g, '');
      const phone = String(body.phone || '').replace(/\D/g, '');
      const password = String(body.password || '');
      let company_id = body.company_id ? String(body.company_id) : null;

      // Admin de empresa só cria motoboys da própria empresa.
      if (!isSuperAdmin) {
        if (role !== 'motoboy') return json({ error: 'Apenas o super admin cria administradores.' }, 403);
        company_id = callerCompany;
        if (!company_id) return json({ error: 'Sua conta não está vinculada a uma empresa.' }, 400);
      }

      if (!name) return json({ error: 'Nome é obrigatório.' }, 400);
      if (!company_id) return json({ error: 'Selecione a empresa.' }, 400);
      if (password.length < 8) return json({ error: 'A senha deve ter pelo menos 8 caracteres.' }, 400);
      if (cpf && cpf.length !== 11) return json({ error: 'CPF deve ter 11 dígitos.' }, 400);
      if (phone && (phone.length < 10 || phone.length > 11)) return json({ error: 'Celular inválido.' }, 400);

      if (role === 'motoboy') {
        // Motoboy usa CPF como login; gera e-mail interno se não informado.
        if (!cpf) return json({ error: 'Informe o CPF do motoboy (é o login dele).' }, 400);
        if (!email) email = `${cpf}@motoboy.rotaexpress.app`;
      } else {
        if (!email) return json({ error: 'E-mail é obrigatório para administradores.' }, 400);
        if (!cpf && !phone) return json({ error: 'Informe CPF ou celular para login.' }, 400);
      }

      const { data: company, error: cErr } = await admin
        .from('companies').select('id,name').eq('id', company_id).maybeSingle();
      if (cErr || !company) return json({ error: 'Empresa não encontrada.' }, 404);

      // Cria o usuário no Supabase Auth (já confirmado).
      const { data: created, error: createErr } = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: { name }
      });
      if (createErr) {
        const msg = /already|registered|exists/i.test(createErr.message)
          ? 'Já existe uma conta com este e-mail.'
          : createErr.message;
        return json({ error: msg }, 409);
      }

      // Cria o perfil vinculado à empresa.
      const { error: profileErr } = await admin.from('admin_profiles').insert({
        id: created.user.id,
        email,
        name,
        cpf: cpf || null,
        phone: phone || null,
        role,
        company_id
      });
      if (profileErr) {
        // rollback: remove o usuário criado para não deixar conta órfã
        await admin.auth.admin.deleteUser(created.user.id);
        const msg = /duplicate|unique/i.test(profileErr.message)
          ? 'Já existe uma conta com este CPF ou celular.'
          : profileErr.message;
        return json({ error: msg }, 409);
      }

      return json({ ok: true, user_id: created.user.id, role });
    }

    // ---------- REDEFINIR SENHA ----------
    if (action === 'password') {
      const user_id = String(body.user_id || '');
      const password = String(body.password || '');
      if (!user_id) return json({ error: 'Usuário não informado.' }, 400);
      if (password.length < 8) return json({ error: 'A senha deve ter pelo menos 8 caracteres.' }, 400);

      // Admin de empresa só redefine senha de motoboys da própria empresa.
      if (!isSuperAdmin) {
        const { data: target } = await admin.from('admin_profiles')
          .select('role,company_id').eq('id', user_id).maybeSingle();
        if (!target || target.role !== 'motoboy' || target.company_id !== callerCompany) {
          return json({ error: 'Sem permissão para alterar esta conta.' }, 403);
        }
      }

      const { error } = await admin.auth.admin.updateUserById(user_id, { password });
      if (error) return json({ error: error.message }, 400);
      return json({ ok: true });
    }

    // ---------- EXCLUIR ADMINISTRADOR ----------
    if (action === 'delete') {
      const user_id = String(body.user_id || '');
      if (!user_id) return json({ error: 'Usuário não informado.' }, 400);
      if (user_id === userData.user.id) {
        return json({ error: 'Você não pode excluir a própria conta.' }, 400);
      }

      // Nunca permite excluir outro super admin.
      const { data: target } = await admin
        .from('admin_profiles').select('role,company_id').eq('id', user_id).maybeSingle();
      if (target?.role === 'super_admin') {
        return json({ error: 'Contas de super admin não podem ser excluídas por aqui.' }, 403);
      }
      // Admin de empresa só exclui motoboys da própria empresa.
      if (!isSuperAdmin && (target?.role !== 'motoboy' || target?.company_id !== callerCompany)) {
        return json({ error: 'Sem permissão para excluir esta conta.' }, 403);
      }

      const { error } = await admin.auth.admin.deleteUser(user_id);
      if (error) return json({ error: error.message }, 400);
      // o perfil é removido em cascata (on delete cascade)
      return json({ ok: true });
    }

    return json({ error: 'Ação desconhecida.' }, 400);
  } catch (e) {
    console.error('admin-users erro:', e);
    return json({ error: 'Erro interno: ' + (e.message || String(e)) }, 500);
  }
});
