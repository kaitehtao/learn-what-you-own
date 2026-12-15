// Deduplicate filing URLs before normalization. Compute both totals from one scan.
export const sourceQuery = `
INSERT OR REPLACE INTO site_source_counts (id, total, by_ticker)
WITH raw(ticker, url) AS (
  SELECT DISTINCT ticker, source_url FROM filing_facts
  UNION ALL
  SELECT ds.ticker, ds.url FROM dossier_sources ds
  JOIN company_dossiers cd ON cd.ticker = ds.ticker AND cd.status = 'published'
  UNION ALL SELECT coalesce(customer_ticker, supplier_ticker), source_url FROM company_relationships
    WHERE customer_ticker IS NOT NULL OR supplier_ticker IS NOT NULL
  UNION ALL SELECT slug, primary_source_url FROM emerging_company_dossiers
  UNION ALL SELECT slug, roadshow_source_url FROM emerging_company_dossiers WHERE roadshow_source_url IS NOT NULL AND roadshow_source_url <> ''
), prepared AS (
  SELECT ticker, url,
    CASE WHEN instr(url, '/Archives/edgar/data/') > 0
      THEN substr(url, instr(url, '/Archives/edgar/data/') + length('/Archives/edgar/data/'))
      ELSE NULL END AS rest
  FROM raw WHERE url LIKE 'https://%'
), normalized AS MATERIALIZED (
  SELECT ticker, CASE
    WHEN rest IS NOT NULL AND instr(rest, '/') > 0 AND instr(substr(rest, instr(rest, '/') + 1), '/') > 0
      THEN 'sec-accession:' || substr(rest, 1, instr(rest, '/') + instr(substr(rest, instr(rest, '/') + 1), '/') - 1)
    ELSE lower(rtrim(url, '/')) END AS source_key
  FROM prepared
)
, counts AS (
  SELECT ticker, COUNT(DISTINCT source_key) AS n FROM normalized WHERE ticker IS NOT NULL GROUP BY ticker
)
SELECT 1, (SELECT COUNT(DISTINCT source_key) FROM normalized), json_group_object(ticker, n) FROM counts`;
