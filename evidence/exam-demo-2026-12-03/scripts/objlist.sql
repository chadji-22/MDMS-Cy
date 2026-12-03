SET NOCOUNT ON;
SELECT (type_desc COLLATE DATABASE_DEFAULT) + ' ' + (name COLLATE DATABASE_DEFAULT) FROM sys.objects WHERE is_ms_shipped = 0 AND type IN ('P','FN','IF','TF','V','TR','U')
  AND name NOT LIKE 'L8[_]%' AND name NOT IN ('DEPARTMENT','DEPENDENT','EMPLOYEE','PROJECT','sysdiagrams','fn_diagramobjects')
  AND name NOT LIKE 'sp[_]%diagram%'
UNION ALL SELECT 'INDEX ' + OBJECT_NAME(object_id) + '.' + (name COLLATE DATABASE_DEFAULT) FROM sys.indexes WHERE name IS NOT NULL AND OBJECTPROPERTY(object_id,'IsMsShipped') = 0
  AND OBJECT_NAME(object_id) NOT LIKE 'L8[_]%' AND OBJECT_NAME(object_id) NOT IN ('DEPARTMENT','DEPENDENT','EMPLOYEE','PROJECT','sysdiagrams')
ORDER BY 1;
