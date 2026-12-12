/*
Migration: 20261212_1420_AlterMAC_PaymentsMethodVenmoZelle
Author: Andres Sosa
Date: 2026-12-12
Description: Allows Venmo and Zelle as payment methods. CK_Payments_Method is recreated with the two new values
             (Cash, Check, Card, ACH, Wire, Financing, Venmo, Zelle, Other). [Method] is varchar(15), so no
             column change. Check constraints are not generated into the API models, so the AutoGenerator
             output does not change; the API's PaymentMethods list carries the values.
Dependencies:
  20261120_0200_AddMAC_InvoicesAndPayments
Expected impact: constraint only; no rows change.
*/

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;
BEGIN TRY
    DECLARE @MigrationName NVARCHAR(255) = N'20261212_1420_AlterMAC_PaymentsMethodVenmoZelle';

    IF EXISTS (SELECT 1 FROM [dbo].[SchemaVersion] WHERE [MigrationName] = @MigrationName AND [Success] = 1)
    BEGIN
        PRINT 'Migration already applied. Skipping...';
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF OBJECT_ID(N'[MAC].[Payments]', N'U') IS NULL
        THROW 50001, 'MAC.Payments is missing. Apply 20261120_0200_AddMAC_InvoicesAndPayments first.', 1;

    IF EXISTS (SELECT 1 FROM sys.check_constraints WHERE [name] = N'CK_Payments_Method' AND [parent_object_id] = OBJECT_ID(N'[MAC].[Payments]'))
        ALTER TABLE [MAC].[Payments] DROP CONSTRAINT [CK_Payments_Method];

    ALTER TABLE [MAC].[Payments] WITH CHECK ADD CONSTRAINT [CK_Payments_Method]
        CHECK ([Method] IN ('Cash', 'Check', 'Card', 'ACH', 'Wire', 'Financing', 'Venmo', 'Zelle', 'Other'));
    PRINT 'CK_Payments_Method now allows Venmo and Zelle.';

    INSERT INTO [dbo].[SchemaVersion] ([MigrationName], [Description], [Success])
    VALUES (@MigrationName, N'Allow Venmo and Zelle payment methods', 1);

    COMMIT TRANSACTION;
    PRINT 'Migration ' + @MigrationName + ' applied successfully.';
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO

/*
ROLLBACK SCRIPT (fails while any payment uses Venmo or Zelle; change those rows first):
-- BEGIN TRANSACTION;
-- ALTER TABLE [MAC].[Payments] DROP CONSTRAINT [CK_Payments_Method];
-- ALTER TABLE [MAC].[Payments] WITH CHECK ADD CONSTRAINT [CK_Payments_Method]
--     CHECK ([Method] IN ('Cash', 'Check', 'Card', 'ACH', 'Wire', 'Financing', 'Other'));
-- DELETE FROM [dbo].[SchemaVersion] WHERE [MigrationName] = N'20261212_1420_AlterMAC_PaymentsMethodVenmoZelle';
-- COMMIT TRANSACTION;
*/
