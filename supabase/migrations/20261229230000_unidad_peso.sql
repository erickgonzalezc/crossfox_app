-- F4-05: cada WOD dice si sus pesos están en kilos o en libras, según el
-- equipo del box (decisión del dueño del gym del 2026-12-29).
--
-- La unidad del box vive en gyms.configuracion.unidad_peso ('kg' o 'lb'; sin
-- valor, kg): el editor la propone al crear un WOD, y el coach la puede cambiar
-- para ese WOD. El atleta la ve junto al WOD.

alter table public.gyms add constraint gyms_configuracion_unidad_peso check (
  not configuracion ? 'unidad_peso' or configuracion ->> 'unidad_peso' in ('kg', 'lb')
);

alter table public.wods
  add column unidad_peso text not null default 'kg' check (unidad_peso in ('kg', 'lb'));

grant update (unidad_peso) on public.wods to authenticated;
