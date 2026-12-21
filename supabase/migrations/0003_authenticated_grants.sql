-- meta_7_ MVP: authenticated rolga jadval huquqlari. RLS qaysi qatorlarni ko'rish/yozishni cheklaydi.
-- 0001_mvp.sql da RLS yoqilgan, lekin jadval GRANT lari yetishmayotgan edi (xato 42501).

grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
grant usage, select on all sequences in schema public to authenticated;

alter default privileges in schema public grant select, insert, update, delete on tables to authenticated;
alter default privileges in schema public grant usage, select on sequences to authenticated;

-- anon faqat nfc_scan RPC orqali ishlaydi (0001 da berilgan)
grant execute on function public.nfc_scan(text, text) to anon;
