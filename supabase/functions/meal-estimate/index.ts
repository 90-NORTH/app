import { createClient } from 'npm:@supabase/supabase-js@2.119.0';
const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type', 'Access-Control-Allow-Methods': 'POST, OPTIONS' };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, 'Content-Type': 'application/json' } });
const MODEL = 'claude-opus-5-5';
const DAILY_LIMIT = 10;
Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    const token = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
    const { data: { user }, error: ue } = await admin.auth.getUser(token);
    if (ue || !user) return json({ error: 'not_logged_in' }, 401);
    const { data: prof } = await admin.from('profiles').select('plan, role').eq('id', user.id).single();
    if (!prof || (prof.plan !== 'commit' && prof.role !== 'coach')) return json({ error: 'commit_only' }, 403);
    const { path, meal, target, lang } = await req.json();
    if (typeof path !== 'string' || !path.startsWith(user.id + '/food/') || path.includes('..')) return json({ error: 'bad_path' }, 400);
    const ok = await admin.rpc('ai_use', { uid: user.id, d: new Date().toISOString().slice(0, 10), lim: DAILY_LIMIT });
    if (ok.error) return json({ error: 'server', detail: ok.error.message }, 500);
    if (ok.data === false) return json({ error: 'limit' }, 429);
    const { data: file, error: fe } = await admin.storage.from('photos').download(path);
    if (fe || !file) return json({ error: 'no_photo' }, 400);
    const buf = new Uint8Array(await file.arrayBuffer());
    let bin = '';
    for (let i = 0; i < buf.length; i += 0x8000) bin += String.fromCharCode(...buf.subarray(i, i + 0x8000));
    const L = ({ nl: 'Dutch', en: 'English', pt: 'European Portuguese' } as Record<string, string>)[String(lang)] ?? 'Dutch';
    const prompt = `You estimate food portions from a photo for a coaching app. Meal: ${String(meal).slice(0, 60)}. The coach's target for this meal: ${String(target).slice(0, 400)}.\nUse hand portions: protein in palms, carbohydrates in fists (cupped hand), vegetables in fists, fats in thumbs. Compare the photo with the target.\nReply ONLY with JSON: {"items":[{"food":"...","portion":"..."}],"match":"plan" or "other","summary":"one or two short, friendly sentences for the client"}. Write food, portion and summary in ${L}. "plan" means it roughly matches the target. If the photo shows no food, return no items, match "other" and say so in the summary.`;
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'x-api-key': Deno.env.get('ANTHROPIC_API_KEY')!, 'anthropic-version': '2023-06-01', 'content-type': 'application/json' },
      body: JSON.stringify({ model: MODEL, max_tokens: 500, messages: [{ role: 'user', content: [{ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: btoa(bin) } }, { type: 'text', text: prompt }] }] }),
    });
    const out = await r.json();
    if (!r.ok) return json({ error: 'ai', detail: out?.error?.message ?? 'unknown' }, 502);
    const txt = (out.content ?? []).map((c: { text?: string }) => c.text ?? '').join('');
    const m = txt.match(/\{[\s\S]*\}/);
    let est;
    try { est = m ? JSON.parse(m[0]) : null; } catch { est = null; }
    if (!est) est = { items: [], match: 'other', summary: txt.slice(0, 200) };
    est.items = Array.isArray(est.items) ? est.items.slice(0, 8).map((x: { food?: string; portion?: string }) => ({ food: String(x.food ?? '').slice(0, 60), portion: String(x.portion ?? '').slice(0, 40) })) : [];
    est.match = est.match === 'plan' ? 'plan' : 'other';
    est.summary = String(est.summary ?? '').slice(0, 300);
    return json(est);
  } catch (e) {
    return json({ error: 'server', detail: String(e) }, 500);
  }
});
