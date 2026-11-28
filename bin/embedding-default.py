#!/app/code/.venv/bin/python
"""Say whether this start has to name the local embedding model.

Cognee 1.6.11 changed its default local model from BAAI/bge-small-en-v1.5 (384 dimensions) to
perplexity-ai/pplx-embed-v1-0.6b (1024), and re-embeds every dataset built with the old one before the API
starts. The package keeps bge-small for installs on the local default, so run-backend.sh names it in the
environment when, and only when, upstream would otherwise choose its default: no embedding setting and no usable
language model key. The condition is upstream's own function, not a copy of it.

Prints "pin" or "keep" as the last line. Any error exits non-zero, and run-backend.sh then stops: starting
without the answer could re-embed stored data.
"""
from cognee.infrastructure.databases.vector.embeddings.config import (
    get_embedding_context_config,
    keyless_embedding_defaults_apply,
)
from cognee.infrastructure.llm.config import get_llm_context_config

apply = keyless_embedding_defaults_apply(get_embedding_context_config(), get_llm_context_config())
print("pin" if apply else "keep", flush=True)
