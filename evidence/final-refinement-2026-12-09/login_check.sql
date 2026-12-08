/* final refinement 12/2026: every demo account logs in with Passw0rd!23 (sp_Login). Rolled back: no audit rows kept. */
SET NOCOUNT ON; SET XACT_ABORT OFF;
DECLARE @r TABLE (email VARCHAR(255), outcome NVARCHAR(200));
DECLARE @accounts TABLE (n INT IDENTITY, email VARCHAR(255));
INSERT INTO @accounts (email) VALUES ('consumer1@example.cy'), ('consumer2@example.cy'), ('consumer11@example.cy'), ('consumer12@example.cy'),
       ('tech1@mdms.cy'), ('tech2@mdms.cy'), ('tech3@mdms.cy'), ('tech4@mdms.cy'), ('officer1@mdms.cy'), ('officer2@mdms.cy'),
       ('dso@mdms.cy'), ('tso@mdms.cy'), ('billing@eacsupply.cy'), ('billing@greenenergy.cy'), ('desk@flexpool.cy'), ('admin@mdms.cy');
CREATE TABLE #l (user_id INT, role_code VARCHAR(20), full_name NVARCHAR(150), approval_status VARCHAR(20), organization_id INT);
DECLARE @i INT = 1, @e VARCHAR(255);
BEGIN TRANSACTION;
WHILE @i <= (SELECT COUNT(*) FROM @accounts)
BEGIN
    SELECT @e = email FROM @accounts WHERE n = @i;
    DELETE FROM #l;
    BEGIN TRY
        INSERT INTO #l EXEC dbo.sp_Login @e, N'Passw0rd!23';
        INSERT INTO @r SELECT @e, CONCAT(N'OK ', role_code, N' ', approval_status) FROM #l;
    END TRY BEGIN CATCH INSERT INTO @r VALUES (@e, CONCAT(N'ERROR ', ERROR_NUMBER(), N' ', ERROR_MESSAGE())); END CATCH
    SET @i += 1;
END
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
SELECT email, outcome FROM @r;
DROP TABLE #l;
