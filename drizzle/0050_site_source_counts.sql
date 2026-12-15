-- One derived public snapshot. A failed refresh leaves the prior row intact.
CREATE TABLE site_source_counts (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  total INTEGER NOT NULL CHECK (total > 0),
  by_ticker TEXT NOT NULL CHECK (json_valid(by_ticker) AND by_ticker <> '{}'),
  refreshed_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
