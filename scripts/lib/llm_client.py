#!/usr/bin/env python3
# shared API / splice / log helpers for the LLM-asm benchmark pipeline.
# Extracted from generate_asm.py so the single-shot flow and the new repair
# orchestrator (generate_with_repair.py) share one implementation.

import os, sys; sys.path[:0] = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), d) for d in ("lib", "generate", "check", "time", "analyze")]  # noqa: E401,E702  script folders
import json
import os
import random
import re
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

# Retry policy for transient gateway failures (504/502/503/429, timeout, conn reset).
# These were the dominant api_error cause in the 2026-09-28 runs (Reasoning-Small /
# Instruction-Tiny 504s on generate turns). Hard errors (auth 401/403, config 4xx/5xx
# bodies) and empty-content responses are NOT retried here (content=None is a caller decision).
MAX_RETRIES = int(os.environ.get("RIVAULT_RETRIES", "2"))
RETRYABLE_STATUS = frozenset({429, 500, 502, 503, 504})
RETRY_BACKOFF_BASE = 2.0      # seconds, then doubled per attempt
RETRY_BACKOFF_MAX = 12.0

# Caps on error detail. An error message/body can be enormous (a page of compiler
# diagnostics, an HTML error page, a long value-repair report, ...). On 2026-09-29
# the x86 run died with a MemoryError while appending an error record (a large
# detail was being json-dumped inside append_call), collapsing the whole run into
# an api_error row. Truncate so error records stay bounded however pathological
# the payload a gateway or model returns.
ERROR_DETAIL_MAX = 400        # chars kept in LlmError messages / error records
ERROR_BODY_MAX = 8192         # bytes read off an HTTP error response for usage
RESOLVE_MAX_TOKENS = 800      # token cap for the --resolve route probe (reasoning models
                              # return empty content at max_tokens=1 or a too-tight cap;
                              # 800 was validated on the deepest-reasoning roster member)


def _clip_error(text, limit=ERROR_DETAIL_MAX):
    """Truncate an error detail to a bounded size, keeping a marker + original length."""
    text = str(text)
    if len(text) <= limit:
        return text
    return text[:limit] + f"... [truncated {len(text) - limit} chars]"


def _backoff(attempt):
    return min(RETRY_BACKOFF_BASE * (2 ** attempt), RETRY_BACKOFF_MAX) \
        + random.uniform(0, 0.5)

SCOP_RE = re.compile(r"(#pragma scop\s*\n)(.*?)(\n\s*#pragma endscop)", re.DOTALL)


class LlmError(Exception):
    """A failed chat/completions call (network, HTTP status, empty content...).
    Carries what the gateway reported so callers can log it like generate_asm.py did."""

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


def split_scop(src):
    """Split a kernel source into (before, region, after) around #pragma scop/endscop."""
    m = SCOP_RE.search(src)
    if not m:
        raise ValueError("no #pragma scop/endscop block found in source")
    before, region, after = src[:m.start(2)], m.group(2), src[m.end(2):]
    return before, region, after


def splice(before, replacement, after):
    return before + replacement + after


def new_call_id():
    """Anti-caching nonce, same as generate_asm.py's random 6-digit id."""
    return f"{random.randint(0, 999999):06d}"


def build_prompt(template_path, kernel_source, call_id=None):
    """Fill a prompt template with the kernel source and an optional anti-cache nonce."""
    template = open(template_path).read()
    prompt = template.format(kernel_source=kernel_source)
    if call_id:
        prompt += f"\n/* call-id: {call_id} */\n"
    return prompt


def strip_fences(content):
    """generate_asm.py's original post-processing: strip leading/trailing markdown fences."""
    return re.sub(r"^```[a-z]*\n|\n```$", "", content.strip())


def resolve_model(alias, *, timeout=REQUEST_TIMEOUT, base_url=None, api_key=None):
    """Return the gateway-resolved underlying model for an alias, as a cheap standalone
    call (a tiny prompt, capped tokens). This is what call_llm's X-Litellm-Model-Name
    would resolve to, captured up front so routing is recorded even before the first real
    exchange (and so a change mid-run — the observed confound — can be detected).

    A 1-token cap was found too small: reasoning models answer empty at max_tokens=1 and
    the probe resolves to None. Use a modest cap (validated: all exact models answer at
    300) so the snapshot records the real resolved model.

    Returns the resolved model id, or None if resolution fails."""
    try:
        r = call_llm(alias, "ping", max_tokens=RESOLVE_MAX_TOKENS, timeout=timeout,
                     base_url=base_url, api_key=api_key)
    except LlmError:
        return None
    return (r or {}).get("underlying_model")


def ready():
    return BACKEND == "claude-cli" or bool(API_KEY)


def call_llm(alias, prompt, *, max_tokens=None, timeout=REQUEST_TIMEOUT,
             base_url=None, api_key=None, temperature=None, top_p=None, seed=None,
             reasoning_effort=None, no_cache=False, extra_body=None, thinking=None):
    """One chat/completions round trip, retrying transient gateway failures
    (504/502/503/429/timeouts) with exponential backoff.

    Sampling: by default a fresh random seed is used and temperature/top_p are left to
    the gateway defaults (exactly the behaviour of the 2026-09-29 runs). Pass
    temperature/top_p/seed to make the call deterministic / sweepable (Phase-1 decode
    tuning); whatever was actually sent is returned under sampling_params so every
    llm_calls.jsonl record self-describes its own sampling.
    no_cache=True asks the LiteLLM gateway neither to serve nor to store a cached answer;
    cache-related response headers are returned under cache_headers.
    extra_body: further request fields sent as given (e.g. chat_template_kwargs), echoed in sampling_params.

    Returns dict(content, underlying_model, usage, cost_usd, key_spend_total_usd,
                 finish_reason, elapsed_seconds, reasoning, sampling_params).
    Raises LlmError on failure (HTTP errors carry usage/cost read from the gateway).
    content=None is reported as LlmError ("empty content ...") and is NOT retried here;
    callers decide whether raising the token cap makes sense (see generate_with_repair).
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


# --- region salvage: turn a messy model answer into a usable #pragma scop replacement ---

THINK_RE = re.compile(r"<\s*/?\s*(?:\w+:)?think(?:ing)?\s*>", re.IGNORECASE)
ASM_KW_RE = re.compile(
    r"(?m)^\s*(?:__asm__(?:\s*\(\s*(?:__)?volatile\s*\))?|__asm\b|_asm\b|asm\b)")


def _asm_block(text):
    """Extract a single inline asm() statement, skipping parens inside strings/comments."""
    m = ASM_KW_RE.search(text)
    if not m:
        return None
    i = text.find("(", m.end())
    if i == -1:
        return None
    depth, j = 0, i
    n = len(text)
    in_str = in_line = in_block = False
    while j < n:
        c = text[j]
        if in_str:
            if c == "\\":
                j += 2
                continue
            if c == '"':
                in_str = False
        elif in_line:
            if c == "\n":
                in_line = False
        elif in_block:
            if c == "*" and j + 1 < n and text[j + 1] == "/":
                in_block = False
                j += 1
        else:
            if c == '"':
                in_str = True
            elif c == "/" and j + 1 < n and text[j + 1] == "/":
                in_line = True
                j += 1
            elif c == "/" and j + 1 < n and text[j + 1] == "*":
                in_block = True
                j += 1
            elif c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
                if depth == 0:
                    end = j + 1
                    while end < n and text[end] in " \t":
                        end += 1
                    if end < n and text[end] == ";":
                        end += 1
                    return text[m.start():end].strip()
        j += 1
    return None


def clean_region(content):
    """Salvage a usable #pragma scop region from a model reply, or None if none exists.

    Strips markdown fences and thinking tags; when the model returned a whole file it
    re-extracts inside #pragma scop; otherwise isolates a single inline asm() block.
    Called on repair replies (and initial replies too); the single-shot faithfull path
    (generate_asm.py) keeps its original strip_fences behaviour."""
    if content is None:
        return None
    text = content.strip()
    text = re.sub(r"^```[a-z]*\s*\n?", "", text)
    text = re.sub(r"\n?\s*```\s*$", "", text)
    text = THINK_RE.sub("", text)
    if "#pragma scop" in text:
        m = re.search(r"(?m)^#pragma scop[^\n]*\n(.*?)(?:(?:\n\s*#pragma endscop)|\Z)",
                      text, re.DOTALL)
        if m:
            return m.group(1).strip()
    block = _asm_block(text)
    return block.strip() if block else None


def save_reasoning(log_path, kernel, slug, tag, reasoning):
    """Write a reasoning trace next to <log_path> under reasoning/.

    tag '' for generation -> <kernel>__<slug>.txt; 'repair1' -> <kernel>__<slug>_repair1.txt.
    Returns the path written, or None when there is no reasoning to save."""
    if not reasoning:
        return None
    reasoning_dir = os.path.join(os.path.dirname(log_path) or ".", "reasoning")
    os.makedirs(reasoning_dir, exist_ok=True)
    name = f"{kernel}__{slug}" + (f"_{tag}" if tag else "") + ".txt"
    path = os.path.join(reasoning_dir, name)
    with open(path, "w") as f:
        f.write(reasoning)
    return path


def append_call(log_path, fields):
    """Append one call record to an llm_calls.jsonl log.

    Serialize the full line before opening the file, then flush: a MemoryError while
    building a record (e.g. an oversized error detail) fails before the file is touched,
    and a later crash can't lose a buffered-but-unwritten line."""
    line = json.dumps(fields) + "\n"
    os.makedirs(os.path.dirname(log_path) or ".", exist_ok=True)
    with open(log_path, "a") as f:
        f.write(line)
        f.flush()


if __name__ == "__main__":
    # `python3 scripts/lib/llm_client.py --resolve aliases...` -> print alias:resolved_model
    # per line, so a run wrapper can snapshot the route table up front.
    import sys
    if len(sys.argv) >= 3 and sys.argv[1] == "--resolve":
        for a in sys.argv[2:]:
            print(f"{a}\t{resolve_model(a)}")
    else:
        print(__doc__)
