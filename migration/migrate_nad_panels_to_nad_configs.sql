/*
 * Moves the NAD of each NAD panel into its own NAD config.
 * Run post-deploy. Running it again changes nothing.
 */
begin transaction isolation level serializable;

-- Panels without an existing NAD config, with the one they were loaded from
create temporary table nad_panel_new_config on commit drop as
select p.id as panel_id, gen_random_uuid() as nad_config_id, source.id as source_id
from studyconfig.nad_panel p
left join diagram.nad_config source on source.id = p.nad_config_uuid
where not exists (select 1 from diagram.nad_config c where c.id = p.current_nad_config_uuid);

-- A copy of the one they were loaded from, or else their initial voltage levels
insert into diagram.nad_config (id, scaling_factor, filter_uuid, filter_name)
select n.nad_config_id, source.scaling_factor, source.filter_uuid, source.filter_name
from nad_panel_new_config n
left join diagram.nad_config source on source.id = n.source_id;

insert into diagram.nad_config_voltage_level (nad_config_entity_id, voltage_level_ids)
select n.nad_config_id, vl.voltage_level_ids
from nad_panel_new_config n
join diagram.nad_config_voltage_level vl on vl.nad_config_entity_id = n.source_id;

insert into diagram.nad_config_voltage_level (nad_config_entity_id, voltage_level_ids)
select distinct n.nad_config_id, vl.voltage_level_id
from nad_panel_new_config n
join studyconfig.nad_panel_initial_voltage_levels vl on vl.panel_id = n.panel_id
where n.source_id is null and vl.voltage_level_id is not null;

insert into diagram.nad_voltage_level_position (id, voltage_level_id, x_position, y_position, x_label_position, y_label_position, nad_config_id)
select gen_random_uuid(), pos.voltage_level_id, pos.x_position, pos.y_position, pos.x_label_position, pos.y_label_position, n.nad_config_id
from nad_panel_new_config n
join diagram.nad_voltage_level_position pos on pos.nad_config_id = n.source_id;

insert into diagram.nad_config_voltage_level_to_omit (nad_config_entity_id, voltage_level_to_omit_ids)
select n.nad_config_id, omit.voltage_level_to_omit_ids
from nad_panel_new_config n
join diagram.nad_config_voltage_level_to_omit omit on omit.nad_config_entity_id = n.source_id;

update studyconfig.nad_panel p
set current_nad_config_uuid = n.nad_config_id
from nad_panel_new_config n
where p.id = n.panel_id;

-- The panel's filter and voltage levels to omit replace those of its NAD config
create temporary table nad_panel_filter on commit drop as
select p.id as panel_id, p.current_nad_config_uuid as nad_config_id, p.filter_uuid, p.filter_name
from studyconfig.nad_panel p
where p.filter_uuid is not null
   or exists (select 1 from studyconfig.nad_panel_voltage_level_to_omit omit where omit.panel_id = p.id);

update diagram.nad_config c
set filter_uuid = f.filter_uuid, filter_name = f.filter_name
from nad_panel_filter f
where c.id = f.nad_config_id;

delete from diagram.nad_config_voltage_level_to_omit omit
using nad_panel_filter f
where omit.nad_config_entity_id = f.nad_config_id;

insert into diagram.nad_config_voltage_level_to_omit (nad_config_entity_id, voltage_level_to_omit_ids)
select distinct f.nad_config_id, omit.voltage_level_id
from nad_panel_filter f
join studyconfig.nad_panel_voltage_level_to_omit omit on omit.panel_id = f.panel_id
where omit.voltage_level_id is not null;

-- Emptied, so that study-config-server drops them
update studyconfig.nad_panel set nad_config_uuid = null, filter_uuid = null, filter_name = null;
delete from studyconfig.nad_panel_voltage_level_to_omit;
delete from studyconfig.nad_panel_initial_voltage_levels;

commit;
