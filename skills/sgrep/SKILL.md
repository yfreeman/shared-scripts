---
name: sgrep
description: Search notes, docs and code with sgrep, which returns ranked passages instead of a wall of matching lines. Use to find where something is explained, discussed or implemented, when you know some of the words or only the idea, or to list every usage of a term. Covers choosing lexical or semantic search, writing good queries, and the one-index-per-repository rule. Triggers on "search my notes", "find where we", "which file explains", sgrep, semantic search.
---

# sgrep

sgrep takes ripgrep-style patterns and flags, and returns the best **passages** (a paragraph or section, a whole
function), ranked. Lexical search reads the live files: no index, no setup, any directory.

## Choose the search

| You have | Use |
|---|---|
| Words that are probably in the text: names, terms, error messages | `sgrep -e word1 -e word2 [PATH]` |
| Only the idea, and the text may use other words | `sgrep --semantic "what the passage says" [PATH]` (git repositories only) |
| Both, or you are not sure | `sgrep -e word --semantic "what it says" [PATH]` |
| A word that may only be in a file's name | `sgrep -e word [PATH]` (matching names come after the passages); add `--names` for more |
| A good passage, and you want others like it | `sgrep --similar path:line [PATH]` (git repositories only) |
| Every usage of a term | `sgrep --all --hits 'term' [PATH]` |

Start with lexical search: it is faster and wins when you know the words. Semantic search wins when your wording differs from
the text. Together they give **two separate lists**, lexical first and then the ones marked `[semantic]`. They are not
merged, and their scores cannot be compared, so judge each list by reading its passages.

## Write lexical queries

- **One `-e` per word.** `sgrep 'red fox'` looks for that exact phrase. `sgrep -e red -e fox` ranks passages by
  either word, with the best matches for both first.
- **Use rare, specific words**, not whole sentences. Filler words only add noise.
- **Word forms:** `deploying` does not find "deployed" unless you add `--stem`, which covers plain English words only (one
  per `-e`). For synonyms, other languages or irregular forms, use a regex: `-e 'docker|podman'`, `-e 'run|ran'`.
- **Name the section as well as the detail.** In Markdown, words from the headings above a passage help it rank:
  `-e rollback -e timeout` favors the timeout paragraph under "Rollback". At least one word must be in
  the passage itself.
- **File names are searched too**, as a separate list marked `[name]` after the passages: the best 5, more with `--names`,
  none with `--no-names` or `--hits`. It helps when a note's title is only in its file name. `release notes` also finds `release-notes.md`. Add `-t all` to include every
  file type, such as PDFs (by name only). A name match says nothing about the contents, so open the file to check.
- `--require P` and `--exclude P` keep or drop passages by their own text (not their headings or the rest of the file).
- Lowercase patterns ignore case; a capital letter makes a pattern case-sensitive (`-i` ignores case, `-s` is exact).
- Narrow with paths, `-t md`, or `-g '*.yml'`. By default only Markdown, text and common code types are searched; any
  `-t`, `-T` or `-g` replaces that default. Files ignored by git are skipped unless you add `--no-ignore`.

## Write semantic queries

- Describe **what the passage says**, in a full phrase: `"how failed jobs are retried"`, not `"retry jobs"`.
- `--semantic` can be repeated to try different wordings; each result keeps its best score, and `phrase` in the JSON says
  which wording found it.
- You can also pass a short, made-up answer written the way the text might say it. That sometimes helps, but it has not
  been measured here, so use it as a second try.
- With `--semantic`, positional arguments are **paths**. Lexical words need `-e`.

## Find similar passages

Once a search finds one good passage, `--similar` finds others close to it in meaning, even in other words: related notes,
code that does much the same, or explanations that need the same edit.

```sh
sgrep --similar docs/design.md:690-697      # paste a location from a result, or use any line in the passage
sgrep --similar src/retry.rs:40 -t rust     # filters and paths narrow it
```

- It is fast and loads no model, but needs the repository's index. It searches the **whole repository** unless you give
  paths, even from a subdirectory.
- It leaves out the rest of the same file (`--same-file` adds it). It cannot be combined with `-e` or `--semantic`.
- Results lean toward the same directory, because file paths are part of the vectors. To look elsewhere, give other paths.
- **A high score does not mean that a passage is related**, and there may be no good match. Read the results. To find every
  use of a term, use `--all --hits` instead.
- If it says the file changed, run `sgrep --refresh` and check the line number again.

## The index: one per git repository

- Semantic search and `--similar` work **only inside a git repository**. Outside one it fails (exit 2): use lexical search instead, and do
  **not** run `git init` just to enable it.
- The index covers the whole repository and is kept at its root (`.sgrep/`, ignored by git). It works from any
  subdirectory, and results stay within the paths you search. **Never try to make one per subdirectory.**
- Worktrees and submodules are repositories of their own. Search one repository at a time.
- If there is no index, add `--index-if-missing` to build it on the first query, or run `sgrep --index`. A first build can
  take minutes (very roughly 30-120 chunks per second), so run it in the background for a large repository. Above 20000
  files it must be started with `sgrep --index`: ask the user first.
- Changed and deleted files drop out of the semantic results, with a warning, and new files are missing until you run `sgrep --refresh`
  (from any directory in the repository). It re-embeds only what changed.
- The model comes from `SGREP_MODEL_DIR`, which is already set. Don't unset it. If something does not work, run
  `sgrep --doctor`: it checks the setup and says what to fix.

## Read the results

```
 1. 1.797  notes/cooking.md:1-4
      # Sourdough
      ...
```

Each result is the rank, score and `path:first-last`, then the passage. (`[name]` results are only the rank, score and path;
in `--json` they are `name` events, not `match` events.) Scores only order the results of one list of one
search. **Open the file at those lines before you rely on a result**: a passage can lack important context.

`--json` prints one event per line (a superset of `rg --json`). Useful fields of a `match` (under `data`):

| Field | Meaning |
|---|---|
| `path.text`, `line_number`, `end_line_number` | Where it is |
| `lines.text` | The passage |
| `context` | Where it sits, outermost first: the headings above it (Markdown) or the enclosing class, impl or element. Not part of the passage |
| `kind`, `symbol` | For code: what it is, and its name |
| `source` | `bm25` (lexical), `semantic` or `similar` |
| `phrase` | The `--semantic` phrase that found it |

If Markdown semantic results never have a `context`, the index was built by an older version. Run `sgrep --index` once; with
the same options, unchanged text is not embedded again. If the index was built with options such as `-t`, `-g` or
`--header`, repeat them, because `--index` (unlike `--refresh`) does not remember them.

To see why a passage ranks where it does, add `--explain`. `--format csv|md|xml` is for handing results to another tool or a
person; for your own use, prefer the default or `--json`. `--min-score` and `--min-similarity` drop low scores, but there
is no good general threshold: look at the scores of a search first, and never take a high score as proof.

Shorter output: `--limit N` (default 20 per list), `--no-text` (locations only), `--hits` (matching lines only). stderr says when
the lexical list is cut short; `--all` returns every lexical match.

## When nothing useful is found

Exit code 1 means no list has results. If only a file name matched, the exit code is 0 but no text matched: open the
file, or continue below.

1. Split a phrase into one `-e` per word, then add `--stem` and synonyms. If it must stay a phrase, try `--overlap 200`: it
   may cross a cut in a long paragraph.
2. Check the file types: try `-t all`, or `-g '*.ext'`. Check whether git ignores the files: `--no-ignore`.
3. In a git repository, try `--semantic`.

Exit codes: 0 found (a passage, a file name or a semantic result), 1 nothing found, 2 error. Read stderr: it names the usual causes.

## Maintenance

- `sgrep --prune` lists indexes that nothing can use. It deletes nothing by itself. **Do not add `--delete` unless the user
  asked for it**, and show them the list first.
- `sgrep --bench FILE` measures search quality on a file of queries with expected results. `sgrep --help` shows the format.

## Examples

```sh
sgrep -e 'retr(y|ies)' -e backoff -t md docs/                      # words, with their forms, in Markdown
sgrep -e rollback -e timeout                                       # a section and a detail
sgrep --index-if-missing --semantic "why we stopped using a queue" # only the idea
sgrep --json --limit 5 -e cache --semantic "when stale entries are dropped" src/
sgrep --all --hits -w parse_config                                 # every usage, matching lines only
```
