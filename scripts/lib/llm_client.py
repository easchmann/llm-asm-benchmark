#!/usr/bin/env python3
# Model calls for scripts/lib/gen_desc.py: one chat/completions request per call (OpenAI-compatible LiteLLM gateway,
# RIVAULT_BASE_URL / RIVAULT_API_KEY), or the claude CLI with LLM_BACKEND=claude-cli; and the call log (append_call).

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import json
import os
import random
import time
import urllib.error
import urllib.request

BASE_URL = os.environ.get("RIVAULT_BASE_URL", "https://api.class2.llm.ai.r-ccs.riken.jp/v1")
API_KEY = os.environ.get("RIVAULT_API_KEY")
BACKEND = os.environ.get("LLM_BACKEND", "http")   # claude-cli: scripts/lib/claude_cli.py, through the Claude subscription
REQUEST_TIMEOUT = 900
# LLM_STREAM=1: stream the answer (server-sent events) and assemble it here. The gateway cuts non-streamed requests
# at 600 s (504), which loses every answer that takes longer; a streamed request is not cut (2026-11-12: MiMo
# faceflux L0, 104k tokens in 1993 s). Same request otherwise; records get "stream": true.
STREAM = os.environ.get("LLM_STREAM") == "1"

# Retries for transient gateway failures (429/500/502/503/504, timeout, connection reset). Other HTTP errors and
# empty answers are not retried; the cell is recorded as no_answer.
MAX_RETRIES = int(os.environ.get("RIVAULT_RETRIES", "2"))
RETRYABLE_STATUS = frozenset({429, 500, 502, 503, 504})
RETRY_BACKOFF_BASE = 2.0      # seconds, then doubled per attempt
RETRY_BACKOFF_MAX = 12.0

# Error messages and bodies (an HTML error page, for example) are cut so that error records stay small.
ERROR_DETAIL_MAX = 400        # chars kept in LlmError messages / error records
ERROR_BODY_MAX = 8192         # bytes read off an HTTP error response for usage


def _clip_error(text, limit=ERROR_DETAIL_MAX):
    """Truncate an error detail to a bounded size, keeping a marker + original length."""
    text = str(text)
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated {len(text) - limit} chars]"


def _backoff(attempt):
    return min(RETRY_BACKOFF_BASE * (2 ** attempt), RETRY_BACKOFF_MAX) \
        + random.uniform(0, 0.5)


class LlmError(Exception):
    """A failed chat/completions call (network, HTTP status, empty content...).
    Carries what the gateway reported (usage, cost, time) so the caller can log it."""

    def __init__(self, message, *, usage=None, cost_usd=None, key_spend=None,
                 elapsed_seconds=None):
        # covers both the direct raise sites and the HTTPError-derived ones, so an
        # oversized gateway body never ends up verbatim in an error record
        super().__init__(_clip_error(message))
        self.usage = usage or {}
        self.cost_usd = cost_usd
        self.key_spend = key_spend
        self.elapsed_seconds = elapsed_seconds
        self.attempts = None


def new_call_id():
    """Random 6-digit call id appended to each prompt so that the gateway never serves a cached answer."""
    return f"{random.randint(0, 999999):06d}"


def ready():
    return BACKEND == "claude-cli" or bool(API_KEY)


def call_llm(alias, prompt, *, max_tokens=None, timeout=REQUEST_TIMEOUT,
             base_url=None, api_key=None, temperature=None, top_p=None, seed=None,
             reasoning_effort=None, no_cache=False, extra_body=None, thinking=None):
    """One chat/completions round trip, retrying transient gateway failures
    (504/502/503/429/timeouts) with exponential backoff.

    Sampling: by default a fresh random seed is sent and temperature/top_p are left to the
    gateway defaults. Whatever was sent is returned under sampling_params, so every call record
    states its own sampling.
    no_cache=True asks the LiteLLM gateway neither to serve nor to store a cached answer;
    cache-related response headers are returned under cache_headers.
    extra_body: further request fields sent as given (e.g. chat_template_kwargs), echoed in sampling_params.

    Returns dict(content, underlying_model, usage, cost_usd, key_spend_total_usd,
                 finish_reason, elapsed_seconds, reasoning, sampling_params).
    Raises LlmError on failure (HTTP errors carry usage/cost read from the gateway).
    content=None is reported as LlmError ("empty content ...") and is not retried.
    LLM_BACKEND=claude-cli sends the prompt through the claude CLI instead (thinking on/off, no temperature/seed)."""
    if BACKEND == "claude-cli":
        if temperature is not None or top_p is not None or seed is not None or max_tokens is not None:
            raise LlmError("the claude CLI cannot set temperature, top_p, seed or max_tokens")
        import claude_cli
        return claude_cli.call(alias, prompt, thinking=thinking, effort=reasoning_effort)
    if thinking:
        raise LlmError("thinking on/off needs LLM_BACKEND=claude-cli")
    base_url = (base_url or BASE_URL).rstrip("/")
    api_key = api_key if api_key is not None else API_KEY
    if not api_key:
        raise LlmError("set RIVAULT_API_KEY first")

    seed = random.randint(1, 2**31 - 1) if seed is None else seed
    # disable_fallbacks: the gateway (LiteLLM) otherwise answers a request for a model whose backend fails with
    # another model and reports success (2026-11-11..16: zai-org/GLM-5.3-Flash answered by MiMo-V2.6-Pro-RL).
    # It is a gateway routing option, not a sampling parameter, so it is not echoed in sampling_params.
    body_dict = {"model": alias, "messages": [{"role": "user", "content": prompt}], "seed": seed,
                 "disable_fallbacks": True}
    if max_tokens is not None:
        body_dict["max_tokens"] = max_tokens
    if temperature is not None:
        body_dict["temperature"] = temperature
    if top_p is not None:
        body_dict["top_p"] = top_p
    if reasoning_effort is not None:
        body_dict["reasoning_effort"] = reasoning_effort
    if no_cache:
        body_dict["cache"] = {"no-cache": True, "no-store": True}
    body_dict.update(extra_body or {})
    sent = dict(body_dict, **({"stream": True, "stream_options": {"include_usage": True}} if STREAM else {}))
    body = json.dumps(sent).encode()
    req = urllib.request.Request(
        f"{base_url}/chat/completions", data=body,
        headers={"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"},
    )
    start = time.time()

    def to_float(x):
        try:
            return float(x)
        except (TypeError, ValueError):
            return None

    # A 4xx/5xx response body can be a megabyte of diagnostics/HTML. Read only a bounded
    # prefix; the error message carries status, and usage is all we need from the body.
    def try_usage(http_err):
        try:
            return json.loads(http_err.read(ERROR_BODY_MAX).decode("utf-8", "replace")
                              or "{}").get("usage", {})
        except Exception:
            return {}

    def run_once(attempt):
        """Single HTTP round trip. Returns (resp_json, http_status, cost, key_spend,
        resolved_model) or raises LlmError for non-retryable / exhausted failures."""
        try:
            http_resp = urllib.request.urlopen(req, timeout=timeout)
        except urllib.error.HTTPError as e:
            status = e.code
            headers = getattr(e, "headers", None)
            cost = to_float(headers.get("X-Litellm-Response-Cost")) if headers else None
            key_spend = to_float(headers.get("X-Litellm-Key-Spend")) if headers else None
            # bounded read: the error body can be huge; we only want usage
            usage = try_usage(e)
            # Pass only the short status/reason so error records stay bounded; a
            # verbose body would otherwise be pulled in wholesale.
            detail = f"HTTP {status}: {e.reason}" if e.reason else f"HTTP {status}"
            if status in RETRYABLE_STATUS and attempt < MAX_RETRIES:
                # let the retry loop handle it; carry cost so it's not lost on success
                retryable = LlmError(detail, usage=usage, cost_usd=cost,
                                     key_spend=key_spend)
                raise _TransientError(retryable) from e
            raise LlmError(detail, usage=usage, cost_usd=cost,
                           key_spend=key_spend,
                           elapsed_seconds=round(time.time() - start, 1)) from e
        except Exception as e:   # urllib.error.URLError (timeout/conn), socket errors...
            if attempt < MAX_RETRIES:
                # timeout / conn reset are transient -> retry; re-raise type via helper
                raise _TransientError(LlmError(str(e),
                                               elapsed_seconds=round(time.time() - start, 1))) from e
            raise LlmError(str(e), elapsed_seconds=round(time.time() - start, 1)) from e

        cost = to_float(http_resp.headers.get("X-Litellm-Response-Cost"))
        key_spend = to_float(http_resp.headers.get("X-Litellm-Key-Spend"))
        resolved_model = http_resp.headers.get("X-Litellm-Model-Name")
        wrong_model = served_elsewhere(alias, http_resp.headers)
        if wrong_model:
            # not transient and not an answer of the requested model: the caller records no_answer, the cell stays open
            http_resp.close()
            raise LlmError(wrong_model, cost_usd=cost, key_spend=key_spend,
                           elapsed_seconds=round(time.time() - start, 1))
        cache_headers = {k.lower(): v for k, v in http_resp.headers.items() if "cache" in k.lower()}
        try:
            resp = read_stream(http_resp) if STREAM else json.loads(http_resp.read())
            if STREAM and cost is None:
                cost = to_float(resp.get("usage", {}).get("cost"))
        except Exception as e:
            if attempt < MAX_RETRIES:
                raise _TransientError(LlmError(str(e),
                                               elapsed_seconds=round(time.time() - start, 1))) from e
            raise LlmError(str(e), elapsed_seconds=round(time.time() - start, 1)) from e
        return resp, http_resp.status, cost, key_spend, resolved_model, cache_headers

    last_err = None
    resp = None
    cost = key_spend = resolved_model = None
    for attempt in range(MAX_RETRIES + 1):
        try:
            resp, status, cost, key_spend, resolved_model, cache_headers = run_once(attempt)
            break
        except LlmError as e:
            e.attempts = attempt + 1
            raise
        except _TransientError as e:
            last_err = e.err
            if attempt < MAX_RETRIES:
                delay = _backoff(attempt)
                print(f"[retry] {alias} transient failure (attempt {attempt + 1}), "
                      f"sleeping {delay:.1f}s: {e.err}")
                time.sleep(delay)
            # else: fall through and raise last_err after the loop
    if resp is None:
        last_err.attempts = MAX_RETRIES + 1
        raise last_err
    attempts = attempt + 1

    elapsed = round(time.time() - start, 1)
    message = resp["choices"][0]["message"]
    content = message["content"]
    finish_reason = resp["choices"][0].get("finish_reason", "unknown")
    if content is None:
        err = LlmError(f"empty content, finish_reason={finish_reason} "
                       "(likely hit max_tokens before finishing)",
                       usage=resp.get("usage", {}), cost_usd=cost,
                       key_spend=key_spend, elapsed_seconds=elapsed)
        err.attempts = attempts
        raise err
    return {
        "content": content,
        "underlying_model": resolved_model or resp.get("model", "unknown"),
        "usage": resp.get("usage", {}),
        "cost_usd": cost,
        "key_spend_total_usd": key_spend,
        "finish_reason": finish_reason,
        "elapsed_seconds": elapsed,
        "attempts": attempts,
        "reasoning": message.get("reasoning_content"),
        "cache_headers": cache_headers,
        "sampling_params": {k: body_dict[k] for k in ("temperature", "top_p", "seed", "reasoning_effort", *(extra_body or {}))
                            if k in body_dict},
        **({"record": {"stream": True}} if STREAM else {}),
    }


def served_elsewhere(alias, headers):
    """None if the gateway served the requested model, else the reason: a fallback was attempted, or the model
    group that answered is not the requested alias. Gateways that send neither header pass."""
    try:
        fallbacks = int(headers.get("X-Litellm-Attempted-Fallbacks") or 0)
    except ValueError:
        fallbacks = 0
    group = headers.get("X-Litellm-Model-Group")
    if fallbacks or (group and group != alias):
        return (f"served by {group or headers.get('X-Litellm-Model-Name') or 'another model'} instead of {alias} "
                f"(gateway fallback, {fallbacks} attempted)")
    return None


def read_stream(http_resp):
    """assemble a streamed chat/completions answer into the shape of a non-streamed response"""
    content, reasoning, finish, usage, model = [], [], None, {}, None
    for line in http_resp:
        line = line.strip()
        if not line.startswith(b"data:") or line == b"data: [DONE]":
            continue
        chunk = json.loads(line[5:])
        if "error" in chunk:
            raise LlmError(f"stream error: {_clip_error(chunk['error'])}")
        model = chunk.get("model", model)
        usage = chunk.get("usage") or usage
        for choice in chunk.get("choices", []):
            delta = choice.get("delta") or {}
            content.append(delta.get("content") or "")
            reasoning.append(delta.get("reasoning_content") or delta.get("reasoning") or "")
            finish = choice.get("finish_reason") or finish
    if finish is None:
        raise LlmError("stream ended without finish_reason")
    message = {"content": "".join(content) if any(content) else None, "reasoning_content": "".join(reasoning) or None}
    return {"choices": [{"message": message, "finish_reason": finish}], "usage": usage, "model": model}


class _TransientError(Exception):
    """Internal: a retryable gateway failure wrapped so the retry loop can catch it
    separately from a terminal LlmError. Carries the underlying LlmError."""
    def __init__(self, err):
        super().__init__(str(err))
        self.err = err


def append_call(log_path, fields):
    """Append one call record to a calls.jsonl log.

    Serialize the full line before opening the file, then flush: a MemoryError while
    building a record (e.g. an oversized error detail) fails before the file is touched,
    and a later crash can't lose a buffered-but-unwritten line."""
    line = json.dumps(fields) + "\n"
    os.makedirs(os.path.dirname(log_path) or ".", exist_ok=True)
    with open(log_path, "a") as f:
        f.write(line)
        f.flush()

