/*******************************************************************************
 * Object Type: Schema
 * Schema: AIQ
 * Name: AIQ
 * Description: AI quoting: the website estimate chat (SosaNuvol/solasta-ai-quoter), which runs on QUADITMAPP001.
 *              Its chats, messages, step events, saved progress and access keys. Only the chat service's login
 *              (role AIQ_ChatService) and dbo use it; the API never reads it, so it is not in the AGC profile.
 * Dependencies: none
 * Author: Andres Sosa
 * Created: 2027-01-01
 ******************************************************************************/
IF SCHEMA_ID(N'AIQ') IS NULL
    EXEC (N'CREATE SCHEMA [AIQ] AUTHORIZATION [dbo]');
GO
