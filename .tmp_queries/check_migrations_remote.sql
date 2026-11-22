SELECT 
  id,
  name,
  owner,
  public
FROM storage.buckets
WHERE name IN ('workforce-leave-documents', 'workforce-payslips', 'attendance-sessions')
ORDER BY name;
