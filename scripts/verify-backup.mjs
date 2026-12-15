import { sha256, verifySql } from "./backup-streams.mjs";
import { readFile, stat } from "node:fs/promises";
import path from "node:path";

const backupDir = path.resolve(process.argv[2] ?? "");
if (!process.argv[2]) throw new Error("Usage: npm run backup:verify -- <backup-directory>");
const manifest = JSON.parse(await readFile(path.join(backupDir, "manifest.json"), "utf8"));
if (manifest.format !== 1 || !Array.isArray(manifest.files)) throw new Error("Unsupported backup manifest.");
for (const expected of manifest.files) {
  const file = path.join(backupDir, expected.path);
  const info = await stat(file);
  const hash = await sha256(file);
  if (info.size !== expected.bytes || hash !== expected.sha256) throw new Error(`Backup integrity failure: ${expected.path}`);
}
await verifySql(path.join(backupDir, "d1-restore.sql"), ["CREATE TABLE companies", "CREATE TABLE `company_dossiers`", "CREATE TABLE `filing_facts`"], "D1");
if (manifest.supabase) {
  await verifySql(path.join(backupDir, "supabase.sql"), ['CREATE SCHEMA "auth"', 'CREATE SCHEMA "public"', 'CREATE SCHEMA "storage"', 'CREATE TABLE "auth"."users"', 'CREATE TABLE "public"."profiles"', 'CREATE TABLE "storage"."objects"'], "Supabase");
  const counts = JSON.parse(await readFile(path.join(backupDir, "supabase-counts.json"), "utf8"));
  for (const relation of ["auth.users", "public.profiles", "storage.buckets", "storage.objects"]) {
    if (!Number.isInteger(Number(counts[relation])) || Number(counts[relation]) < 0) throw new Error(`Invalid Supabase source count for ${relation}.`);
  }
}
console.log(`Verified ${manifest.files.length} backup files from ${manifest.createdAt}.`);
