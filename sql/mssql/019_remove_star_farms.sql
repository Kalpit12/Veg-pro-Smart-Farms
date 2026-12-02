/*
  Remove the "Star" and "Star Farm" farm masters (requested by VegPro before
  uploading new Star farm data).

  Deletes each listed farm and everything that belongs to it: greenhouses,
  scouting records/observations, scouting walks/route points, infestation
  reports, sprays, activities, QR codes and site-access ticks.
  Other farms (e.g. Galaxy), users, categories and varieties are NOT touched.

  HOW TO RUN (SSMS, database Scouting)
    1. Optional backup:
         BACKUP DATABASE Scouting TO DISK = N'D:\Backups\Scouting_before_star_removal.bak' WITH INIT;
    2. Run as-is  -> PREVIEW: shows the farms and how many rows would be removed.
    3. Set @Confirm = 1 and run again.
*/
USE Scouting;
GO
SET NOCOUNT ON;

DECLARE @Confirm BIT = 0;  /* 1 = delete */

DECLARE @Farms TABLE (id UNIQUEIDENTIFIER PRIMARY KEY, name NVARCHAR(200));
INSERT INTO @Farms (id, name)
SELECT id, name FROM dbo.farms
WHERE LTRIM(RTRIM(name)) IN (N'Star', N'Star Farm');

IF NOT EXISTS (SELECT 1 FROM @Farms)
BEGIN
  PRINT N'No farm named "Star" or "Star Farm" found. Nothing to do.';
  RETURN;
END;

/* --- Preview --- */
SELECT f.name AS farm_to_remove, f.id,
  (SELECT COUNT(*) FROM dbo.greenhouses          x WHERE x.farm_id = f.id) AS greenhouses,
  (SELECT COUNT(*) FROM dbo.scouting_records     x WHERE x.farm_id = f.id) AS scouting_records,
  (SELECT COUNT(*) FROM dbo.scouting_rounds      x WHERE x.farm_id = f.id) AS scouting_walks,
  (SELECT COUNT(*) FROM dbo.infestation_hotspots x WHERE x.farm_id = f.id) AS infestation_reports,
  (SELECT COUNT(*) FROM dbo.spray_treatments     x WHERE x.farm_id = f.id) AS sprays
FROM @Farms f;

IF @Confirm = 0
BEGIN
  PRINT N'Preview only. Set @Confirm = 1 and run again.';
  RETURN;
END;

BEGIN TRY
  BEGIN TRANSACTION;

  DELETE o FROM dbo.scouting_observations o
  JOIN dbo.scouting_records r ON r.id = o.record_id
  JOIN @Farms f ON f.id = r.farm_id;

  DELETE r FROM dbo.scouting_records r JOIN @Farms f ON f.id = r.farm_id;
  PRINT N'  scouting_records removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  DELETE p FROM dbo.scouting_route_points p
  JOIN dbo.scouting_rounds rd ON rd.id = p.round_id
  JOIN @Farms f ON f.id = rd.farm_id;

  DELETE rd FROM dbo.scouting_rounds rd JOIN @Farms f ON f.id = rd.farm_id;
  PRINT N'  scouting walks removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  DELETE s FROM dbo.spray_treatments s
  WHERE s.farm_id IN (SELECT id FROM @Farms)
     OR s.hotspot_id IN (SELECT h.id FROM dbo.infestation_hotspots h WHERE h.farm_id IN (SELECT id FROM @Farms));
  PRINT N'  sprays removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  DELETE h FROM dbo.infestation_hotspots h JOIN @Farms f ON f.id = h.farm_id;
  PRINT N'  infestation reports removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  IF OBJECT_ID(N'dbo.activities', N'U') IS NOT NULL
    EXEC (N'DELETE a FROM dbo.activities a WHERE a.farm_id IN (SELECT id FROM dbo.farms WHERE LTRIM(RTRIM(name)) IN (N''Star'', N''Star Farm''))');
  IF OBJECT_ID(N'dbo.qr_codes', N'U') IS NOT NULL
    EXEC (N'DELETE q FROM dbo.qr_codes q WHERE q.farm_id IN (SELECT id FROM dbo.farms WHERE LTRIM(RTRIM(name)) IN (N''Star'', N''Star Farm''))');

  IF OBJECT_ID(N'dbo.supervisor_greenhouse_access', N'U') IS NOT NULL
    DELETE a FROM dbo.supervisor_greenhouse_access a
    JOIN dbo.greenhouses g ON g.id = a.greenhouse_id
    JOIN @Farms f ON f.id = g.farm_id;

  DELETE g FROM dbo.greenhouses g JOIN @Farms f ON f.id = g.farm_id;
  PRINT N'  greenhouses removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  DELETE fm FROM dbo.farms fm JOIN @Farms f ON f.id = fm.id;
  PRINT N'Farms removed: ' + CAST(@@ROWCOUNT AS NVARCHAR(20));

  COMMIT TRANSACTION;
  PRINT N'Star farm masters removed.';
END TRY
BEGIN CATCH
  IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
  DECLARE @msg NVARCHAR(4000) = ERROR_MESSAGE();
  RAISERROR(N'Failed, nothing changed: %s', 16, 1, @msg);
END CATCH;
GO
