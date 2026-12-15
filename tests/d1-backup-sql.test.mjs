import assert from "node:assert/strict";
import { mkdtemp, readFile, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { normalizedD1RestoreSql, normalizeD1RestoreFile, restoreD1WithSqlite } from "../scripts/d1-backup-sql.mjs";

test("normalizes and restores a D1 export atomically", async () => {
  const raw = [
    "CREATE TABLE child (id INTEGER PRIMARY KEY, company_ticker TEXT REFERENCES companies(ticker));",
    "CREATE TABLE companies (ticker TEXT PRIMARY KEY NOT NULL);",
    "CREATE TABLE company_dossiers (ticker TEXT PRIMARY KEY NOT NULL);",
    "CREATE TABLE filing_facts (id INTEGER PRIMARY KEY NOT NULL);",
    "INSERT INTO companies VALUES ('AAPL');",
    "INSERT INTO company_dossiers VALUES ('AAPL');",
    "INSERT INTO filing_facts VALUES (1);",
    "",
  ].join("\n");
  const normalized = normalizedD1RestoreSql(raw);
  assert.match(normalized, /^BEGIN IMMEDIATE;\nCREATE TABLE companies/);
  assert.match(normalized, /COMMIT;\n$/);

  const directory = await mkdtemp(path.join(os.tmpdir(), "lwyo-d1-test-"));
  const sqlFile = path.join(directory, "restore.sql");
  await writeFile(sqlFile, normalized);
  const counts = restoreD1WithSqlite(sqlFile, path.join(directory, "restore.sqlite"));
  assert.deepEqual(counts, [{ companies: 1, dossiers: 1, filing_facts: 1 }]);

  const rawFile = path.join(directory, "raw.sql");
  const streamedFile = path.join(directory, "streamed.sql");
  await writeFile(rawFile, raw);
  await normalizeD1RestoreFile(rawFile, streamedFile);
  assert.equal(await readFile(streamedFile, "utf8"), normalized);
});

test("checks SQL markers across stream boundaries and hashes the entire file", async () => {
  const { sha256, verifySql } = await import("../scripts/backup-streams.mjs");
  const { createHash } = await import("node:crypto");
  const directory = await mkdtemp(path.join(os.tmpdir(), "lwyo-stream-test-"));
  const file = path.join(directory, "dump.sql");
  const sql = " ".repeat(65530) + "CREATE TABLE companies (ticker TEXT);" + " ".repeat(70000);
  await writeFile(file, sql);
  await verifySql(file, ["CREATE TABLE companies"], "D1");
  await assert.rejects(verifySql(file, ["CREATE TABLE missing"], "D1"), /missing/);
  assert.equal(await sha256(file), createHash("sha256").update(sql).digest("hex"));
});

test("source totals deduplicate filing URLs and SEC accessions across companies", async () => {
  const { sqliteBinary } = await import("../scripts/d1-backup-sql.mjs");
  const { execFileSync } = await import("node:child_process");
  const route = await readFile(new URL("../app/data/siteSourceCounts.ts", import.meta.url), "utf8");
  const query = route.split("const sourceQuery = `")[1].split("`")[0];
  const migration = await readFile(new URL("../drizzle/0050_site_source_counts.sql", import.meta.url), "utf8");
  const sql = `
    ${migration}
    CREATE TABLE filing_facts(ticker, source_url);
    CREATE TABLE dossier_sources(ticker, url);
    CREATE TABLE company_dossiers(ticker, status);
    CREATE TABLE company_relationships(customer_ticker, supplier_ticker, source_url);
    CREATE TABLE emerging_company_dossiers(slug, primary_source_url, roadshow_source_url);
    INSERT INTO filing_facts VALUES ('A','https://sec.gov/Archives/edgar/data/1/123/a.htm'),
      ('A','https://sec.gov/Archives/edgar/data/1/123/a.htm'),
      ('B','https://sec.gov/Archives/edgar/data/1/123/b.htm');
    INSERT INTO company_dossiers VALUES ('A','published'), ('B','draft');
    INSERT INTO dossier_sources VALUES ('A','https://example.org/'), ('B','https://private.example/');
    ${query};
    ${query};
    SELECT total, by_ticker FROM site_source_counts;
  `;
  const rows = JSON.parse(execFileSync(sqliteBinary(), ["-json", ":memory:", sql], { encoding: "utf8" }));
  assert.equal(rows.length, 1);
  assert.equal(rows[0].total, 2);
  assert.deepEqual(JSON.parse(rows[0].by_ticker), { A: 2, B: 1 });
});
