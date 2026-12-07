-- Fixed bounded catalogue. Each result section has a 1000-row acceptance cap.
-- Native definitions remain in the dumps. No whole-estate data counts.
SELECT 'L2_SECTION settings';
SELECT VERSION(),@@version_compile_machine,@@global.sql_mode,@@global.time_zone,@@system_time_zone,@@global.character_set_server,@@global.collation_server,@@lower_case_table_names,@@session.sql_mode,@@session.time_zone,@@session.character_set_client,@@session.collation_connection;
SELECT 'L2_SECTION schemas';
SELECT SCHEMA_NAME,DEFAULT_CHARACTER_SET_NAME,DEFAULT_COLLATION_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY SCHEMA_NAME LIMIT 1001;
SELECT 'L2_SECTION objects';
SELECT TABLE_SCHEMA,TABLE_NAME,TABLE_TYPE,COALESCE(ENGINE,''),COALESCE(TABLE_COLLATION,'') FROM information_schema.TABLES WHERE TABLE_SCHEMA IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY TABLE_SCHEMA,TABLE_NAME LIMIT 1001;
SELECT 'L2_SECTION routines';
SELECT ROUTINE_SCHEMA,ROUTINE_NAME,ROUTINE_TYPE,DEFINER,SECURITY_TYPE FROM information_schema.ROUTINES WHERE ROUTINE_SCHEMA IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY ROUTINE_SCHEMA,ROUTINE_NAME LIMIT 1001;
SELECT 'L2_SECTION triggers';
SELECT TRIGGER_SCHEMA,TRIGGER_NAME,EVENT_OBJECT_TABLE,DEFINER FROM information_schema.TRIGGERS WHERE TRIGGER_SCHEMA IN ('cycling_platform_admin','cycling_platform_raw','cycling_platform_reference','cycling_platform_silver','cycling_platform_gold') ORDER BY TRIGGER_SCHEMA,TRIGGER_NAME LIMIT 1001;
SELECT 'L2_SECTION events';
-- Server-wide inventory: enabled autonomous events anywhere require owner review.
SELECT EVENT_SCHEMA,EVENT_NAME,STATUS,DEFINER FROM information_schema.EVENTS ORDER BY EVENT_SCHEMA,EVENT_NAME LIMIT 1001;
SELECT 'L2_SECTION ledger';
SELECT migration_version,migration_filename,migration_checksum,applied_at FROM cycling_platform_admin.schema_migration ORDER BY migration_version LIMIT 1001;
SELECT 'L2_SECTION source';
SELECT source_id,source_name,is_active FROM cycling_platform_admin.data_source ORDER BY source_id LIMIT 1;
SELECT 'L2_SECTION raw';
SELECT activity_id,source_id,run_id,SHA2(CAST(raw_payload AS CHAR),256) FROM cycling_platform_raw.activities ORDER BY activity_id LIMIT 1;
SELECT 'L2_SECTION identity';
SELECT activity_key,identity_status,identity_origin FROM cycling_platform_silver.activity_identity ORDER BY activity_key LIMIT 1;
SELECT 'L2_SECTION mapping';
SELECT m.source_id,HEX(m.source_activity_id),m.activity_key,i.identity_status FROM (SELECT source_id,source_activity_id,activity_key FROM cycling_platform_silver.activity_source_map ORDER BY source_id,source_activity_id LIMIT 1) m LEFT JOIN cycling_platform_silver.activity_identity i ON i.activity_key=m.activity_key;
SELECT 'L2_SECTION gold';
SELECT activity_id,metric_name,duration_seconds,peak_value,sample_count,calculation_version FROM cycling_platform_gold.activity_best_efforts ORDER BY activity_id,metric_name,duration_seconds LIMIT 1;
SELECT 'L2_SECTION reference';
SELECT planned_event_id,event_key FROM cycling_platform_reference.planned_events ORDER BY planned_event_id LIMIT 1;
