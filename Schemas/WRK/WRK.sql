/*******************************************************************************
 * Object Type: Schema
 * Schema: WRK
 * Name: WRK
 * Description: Workforce: installers, helpers and sales reps (employees and 1099 contractors), the
 *              agreements they sign, install jobs with their crews, daily work logs and expenses,
 *              sales credits and floor prices, and one earnings ledger with the payouts that pay it.
 *              Replaces the legacy RSU and CME tables for Solasta (quadradia/Solasta_Database#118).
 * Dependencies: none
 * Author: Andres Sosa
 * Created: 2026-12-18
 ******************************************************************************/
IF SCHEMA_ID(N'WRK') IS NULL
    EXEC (N'CREATE SCHEMA [WRK] AUTHORIZATION [dbo]');
GO
