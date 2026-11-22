SELECT 
  version, 
  name, 
  installed_on AT TIME ZONE 'UTC' as installed_on,
  execution_time_ms
FROM _realtime.schema_migrations
ORDER BY version ASC;
