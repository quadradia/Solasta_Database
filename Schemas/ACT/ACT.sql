/*******************************************************************************
 * Object Type: Schema
 * Schema: ACT
 * Name: ACT
 * Description: Activities for staff: tasks (the to-dos of sales reps, CSRs and installers, each tied to the
 *              lead, customer, quote, invoice, appointment or conversation it is about) and, later,
 *              notifications and notification preferences.
 * Dependencies: none
 * Author: Andres Sosa
 * Created: 2026-12-17
 ******************************************************************************/
IF SCHEMA_ID(N'ACT') IS NULL
    EXEC (N'CREATE SCHEMA [ACT] AUTHORIZATION [dbo]');
GO
