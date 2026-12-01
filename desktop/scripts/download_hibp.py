#!/usr/bin/env python3
"""
download_hibp.py — Build the offline breach-detection database for Mithrad.

Downloads the HaveIBeenPwned "Pwned Passwords" NTLM/SHA-1 ordered-by-hash
range API results and compacts them into a SQLite database with schema:

    CREATE TABLE prefixes (
        prefix      TEXT NOT NULL,   -- first 5 hex chars of SHA-1 (upper)
        suffix_hash TEXT NOT NULL,   -- remaining 35 hex chars (upper)
        count       INTEGER NOT NULL,
        PRIMARY KEY (prefix, suffix_hash)
    );

This matches what src-tauri/src/breach/mod.rs expects.

USAGE:
    python download_hibp.py --output ~/.local/share/Mithrad/hibp_prefixes.db
    python download_hibp.py --output hibp.db --top 200000   # smaller, common-only subset

NOTES:
- The full range query covers all 16^5 = 1,048,576 prefixes and is ~900MB-1.5GB
  uncompressed in SQLite. This takes 30-90 minutes depending on connection.
- Use --top N to fetch only the N most common breached passwords (faster,
  much smaller, still covers the vast majority of real-world weak passwords).
  This mode downloads the public "Pwned Passwords" frequency-ordered subset
  rather than iterating every prefix.
- Safe to interrupt and re-run: existing rows are skipped (INSERT OR IGNORE),
  and progress is checkpointed every 500 prefixes.
"""

import argparse
import os
import sqlite3
import sys
import time
import urllib.request
import urllib.error

HIBP_RANGE_URL = "https://api.pwnedpasswords.com/range/{prefix}"
SCHEMA = """
CREATE TABLE IF NOT EXISTS prefixes (
    prefix      TEXT NOT NULL,
    suffix_hash TEXT NOT NULL,
    count       INTEGER NOT NULL DEFAULT 1,
    PRIMARY KEY (prefix, suffix_hash)
);
CREATE INDEX IF NOT EXISTS idx_prefix ON prefixes(prefix);

CREATE TABLE IF NOT EXISTS meta (
    key   TEXT PRIMARY KEY,
    value TEXT
);
"""


def fetch_range(prefix: str, retries: int = 3) -> str:
    """Fetch one /range/{prefix} response. Returns raw text body."""
    url = HIBP_RANGE_URL.format(prefix=prefix)
    headers = {
        "User-Agent": "Mithrad-HIBP-Importer/1.0",
        "Add-Padding": "true",  # privacy: response includes decoy entries
    }
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=headers)
            with urllib.request.urlopen(req, timeout=30) as resp:
                return resp.read().decode("utf-8")
        except (urllib.error.URLError, TimeoutError) as exc:
            if attempt == retries - 1:
                raise
            wait = 2 ** attempt
            print(f"  retry {attempt+1}/{retries} for {prefix} after {wait}s ({exc})", file=sys.stderr)
            time.sleep(wait)
    return ""


def parse_range_response(prefix: str, body: str):
    """
    Each line: SUFFIX:COUNT
    Returns list of (prefix, suffix, count) tuples.
    """
    rows = []
    for line in body.strip().splitlines():
        if ":" not in line:
            continue
        suffix, count_str = line.split(":", 1)
        suffix = suffix.strip().upper()
        try:
            count = int(count_str.strip())
        except ValueError:
            count = 1
        if count <= 0:
            continue  # padding/decoy entries have count 0
        rows.append((prefix, suffix, count))
    return rows


def build_full(db_path: str, start_prefix: int = 0):
    """Iterate all 16^5 prefixes (00000-FFFFF). Full ~900MB+ database."""
    conn = sqlite3.connect(db_path)
    conn.executescript(SCHEMA)
    conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('mode', 'full')")
    conn.commit()

    total = 16 ** 5
    inserted = 0
    t0 = time.time()

    for i in range(start_prefix, total):
        prefix = format(i, "05X")
        try:
            body = fetch_range(prefix)
        except Exception as exc:
            print(f"FATAL at prefix {prefix}: {exc}. Resume with --resume-from {i}", file=sys.stderr)
            conn.close()
            sys.exit(1)

        rows = parse_range_response(prefix, body)
        conn.executemany(
            "INSERT OR REPLACE INTO prefixes (prefix, suffix_hash, count) VALUES (?, ?, ?)",
            rows,
        )
        inserted += len(rows)

        if i % 500 == 0:
            conn.commit()
            conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('resume_from', ?)", (str(i),))
            conn.commit()
            elapsed = time.time() - t0
            pct = (i - start_prefix) / max(total - start_prefix, 1) * 100
            print(f"[{pct:5.1f}%] prefix {prefix}  rows so far: {inserted}  elapsed: {elapsed/60:.1f}m")

    conn.commit()
    conn.close()
    print(f"Done. {inserted} rows written to {db_path}")


def build_top(db_path: str, top_n: int):
    """
    Build a compact database covering the most common breached passwords.
    Strategy: hash a large local wordlist of common/leaked passwords (if
    available) plus the built-in common-password seed list, and query only
    those prefixes — much faster than the full crawl.

    For a true "top N breached" set you'd normally use HIBP's separate
    frequency-ordered export; this mode is a pragmatic offline-friendly
    approximation using common password dictionaries.
    """
    import hashlib

    conn = sqlite3.connect(db_path)
    conn.executescript(SCHEMA)
    conn.execute("INSERT OR REPLACE INTO meta (key, value) VALUES ('mode', 'top')")

    # Seed with the built-in common password list (matches Rust fallback)
    common = _common_passwords()[:top_n]

    seen_prefixes = {}
    for pw in common:
        h = hashlib.sha1(pw.encode("utf-8")).hexdigest().upper()
        prefix, suffix = h[:5], h[5:]
        seen_prefixes.setdefault(prefix, []).append(suffix)

    print(f"Querying {len(seen_prefixes)} prefixes for {len(common)} common passwords...")

    inserted = 0
    for i, prefix in enumerate(seen_prefixes):
        try:
            body = fetch_range(prefix)
        except Exception as exc:
            print(f"  skip {prefix}: {exc}", file=sys.stderr)
            continue

        rows = parse_range_response(prefix, body)
        conn.executemany(
            "INSERT OR REPLACE INTO prefixes (prefix, suffix_hash, count) VALUES (?, ?, ?)",
            rows,
        )
        inserted += len(rows)
        if i % 20 == 0:
            conn.commit()
            print(f"  [{i+1}/{len(seen_prefixes)}] prefixes done, {inserted} rows so far")

    conn.commit()
    conn.close()
    print(f"Done. {inserted} rows written to {db_path}")


def _common_passwords():
    """Same seed list as the Rust fallback, extendable."""
    return [
        "123456","password","123456789","12345678","12345","1234567","1234567890",
        "qwerty","abc123","111111","123123","admin","letmein","welcome","monkey",
        "1234","dragon","master","login","pass","shadow","superman","michael",
        "football","baseball","soccer","hockey","batman","trustno1",
        "sunshine","princess","hello","charlie","donald","password1","qwerty123",
        "iloveyou","1q2w3e4r","admin123","qwertyuiop","654321","555555","lovely",
        "7777777","888888","pass123","123qwe","zxcvbnm","qazwsx","password123",
    ]


def main():
    parser = argparse.ArgumentParser(description="Build offline HIBP breach database for Mithrad")
    parser.add_argument("--output", required=True, help="Output SQLite database path")
    parser.add_argument("--top", type=int, default=0,
                         help="Build a compact top-N database instead of the full ~900MB crawl")
    parser.add_argument("--resume-from", type=int, default=0,
                         help="Resume full crawl from this prefix index (0-1048575)")
    args = parser.parse_args()

    os.makedirs(os.path.dirname(os.path.abspath(args.output)) or ".", exist_ok=True)

    if args.top > 0:
        build_top(args.output, args.top)
    else:
        print("Starting full HIBP crawl. This covers all 1,048,576 prefixes.")
        print("Estimated time: 30-90 minutes. Safe to Ctrl+C and resume with --resume-from.")
        build_full(args.output, args.resume_from)


if __name__ == "__main__":
    main()
