-- Una cancelación como el atleta :usuario, de la reserva :reserva, que tarda
-- :espera segundos en confirmarse (para que la otra conexión llegue en medio).
\set ON_ERROR_STOP on
begin;
set local role authenticated;
select set_config('request.jwt.claims', format('{"sub":"%s","role":"authenticated"}', :'usuario'), true);
select public.cancelar_reserva(:'reserva');
select pg_sleep(:espera);
commit;
