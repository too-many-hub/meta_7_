-- Bot (service_role) uchun jadval va funksiya huquqlari.
-- Yangi sb_secret_... kaliti service_role rolida ishlaydi va RLS ni chetlab o'tadi.
-- Supabase SQL Editor da 0001_mvp.sql dan keyin bir marta Run qiling.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

alter default privileges in schema public grant all on tables to service_role;
alter default privileges in schema public grant all on sequences to service_role;
alter default privileges in schema public grant execute on functions to service_role;
