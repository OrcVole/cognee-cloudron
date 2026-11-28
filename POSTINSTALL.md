## Sign in

Open the app and go to **Sign in**. **The form is pre-filled with upstream's own defaults
(`default_user@example.com` and a placeholder password). They are not valid here: replace both.**

- The administrator's address is the content of `/app/data/admin-email`. It starts as
  `admin@<this app's domain>`; change it with `/app/code/set-admin-email.sh you@example.com` from a
  Terminal for this app. Do not change it any other way: Cognee finds its administrator by address, and a
  mismatch silently creates a second administrator with no password.
- The password is generated once at first start and kept in `/app/data/.secrets/env` as
  `DEFAULT_USER_PASSWORD` (File Manager or Terminal). It never changes unless you change it in the app.

## First use is slow

The local extraction and embedding models are downloaded the first time they are needed (about 850 MB
together) into `/app/models`. They are **not included in backups** (they are large and can be fetched again), so after
a restore the first `cognify` downloads them again and needs outbound internet access, as it does on a new
install. Later runs reuse them.

The local embedding model is `BAAI/bge-small-en-v1.5` (384 dimensions). Cognee 1.6.11 made a larger model its
default; this package keeps the previous one while there is no embedding setting and no language model key.

## Add a language model (optional)

Without one, entities are extracted by the small local model and answer-style searches are unavailable.
With a language model **and** an embedding endpoint configured, neither local model is downloaded or loaded: a
348-document run this way left the model folder empty and the app at about 2.4 GB, against 5.3 GB with the local
models. The memory limit can then be lowered. With a language model and **no** embedding setting, Cognee does
not use the local embedding model: it embeds through OpenAI with the language model key, and with a provider other
than OpenAI it refuses to ingest until embedding settings are given. If the app already holds data embedded
locally, add `EMBEDDING_PROVIDER=fastembed` and `EMBEDDING_MODEL=BAAI/bge-small-en-v1.5` together with the language
model settings to go on using it.
To use any OpenAI-compatible endpoint, set these in the app's environment and restart:

```text
LLM_PROVIDER=custom
LLM_MODEL=openai/<model name>
LLM_ENDPOINT=https://llm.example.com/v1
LLM_API_KEY=<key>
EMBEDDING_PROVIDER=openai_compatible
EMBEDDING_ENDPOINT=https://embeddings.example.com/v1
EMBEDDING_MODEL=<model name>
EMBEDDING_DIMENSIONS=<the model's vector size>
EMBEDDING_API_KEY=<key>
```

**Choose the embedding model before adding data.** The vector size is fixed when a dataset is first
indexed; changing the model later means starting that dataset again. If your server rejects a parameter
such as `reasoning_effort`, set `LLM_ARGS={"reasoning_effort":"low","allowed_openai_params":["reasoning_effort"]}`:
without the allow-list the call fails and Cognee reports a connection timeout.

## LanceDB maintenance

Upstream no longer prunes LanceDB, so a daily job (03:30) compacts it and removes versions older than 7 days; the
latest version is never removed. Set `COGNEE_LANCEDB_RETENTION_DAYS=<days>` in the app's environment to change
that. Without pruning, the number of files in the backed-up data directory grows with every write.

## Calling the API from other programs

Create a key on the **API Keys** page (or `POST /api/v1/auth/api-keys`) and send it as `X-Api-Key`.
Interactive API documentation is at `/docs`.

## Good to know

- Registration is closed (`/api/v1/auth/register` answers 403). Add users as the administrator.
- Everything Cognee stores, including your documents, is under `/app/data` and in the PostgreSQL addon.
  Turn on backup encryption in the platform settings if the backups leave your server.
- The memory limit is 8 GiB, measured: ingesting about 350 documents with the local extraction and
  embedding models peaked at 7.3 GB, of which 5.3 GB was held by the app itself. **That memory is not
  released afterwards**: the loaded models stay resident until the app restarts. At the previous 4 GiB the
  same load ran into the limit and swapped about 2 GB. If you ingest far more than that, or load a large
  language model's client libraries alongside, check the app's memory graph.
