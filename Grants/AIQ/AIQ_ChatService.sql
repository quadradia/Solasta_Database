/*******************************************************************************
 * Object Type: Grant Script
 * Schema: AIQ
 * Target: AIQ_ChatService (role)
 * Description: The website estimate chat's SQL login reads and writes the AIQ schema, and nothing else in
 *              SOL_MAIN. Make the login and add it to the role once, by hand (see migration
 *              20270101_2345_CreateAIQ_EstimateChat); its password lives only in the service's settings on
 *              QUADITMAPP001.
 * Author: Andres Sosa
 * Created: 2027-01-01
 * Migrations: 20270101_2345_CreateAIQ_EstimateChat
 ******************************************************************************/
IF DATABASE_PRINCIPAL_ID(N'AIQ_ChatService') IS NULL
    CREATE ROLE [AIQ_ChatService] AUTHORIZATION [dbo];
GO
GRANT SELECT, INSERT, UPDATE, DELETE ON SCHEMA::[AIQ] TO [AIQ_ChatService];
GO
