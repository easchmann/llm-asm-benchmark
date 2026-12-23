# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 calling convention:
#   rdi = n        (number of sorted elements, >= 1)
#   rsi = sorted   (pointer to non-decreasing array of n longs)
#   rdx = q        (number of queries, >= 1)
#   rcx = keys     (pointer to q keys)
#   r8  = idx      (output pointer, q results)
#
# For each key k, finds the first index i with sorted[i] >= k (or n if none)
# using binary search, and stores i into idx[j].
#
# Register usage:
#   rdi : hi (upper bound of search interval, initialized to n)
#   rsi : sorted pointer
#   rdx : q (outer loop bound)
#   rcx : keys pointer
#   r8  : idx pointer
#   r9  : query index j
#   r10 : current key
#   r11 : lo (lower bound of search interval)
#   rax : mid scratch / temporary
#
# No callee-saved registers are modified; no function calls; SSE/AVX not
# needed for this scalar binary-search implementation.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    xor     r9d, r9d                 # j = 0 (write r9d to clear full r9)

.Lquery_loop:                            # do { ... } while (j < q)  -- q >= 1
    mov     r10, qword ptr [rcx + r9*8]  # key = keys[j]
    xor     r11d, r11d               # lo = 0
    mov     rdi, rdx                 # placeholder overwritten below
    mov     rdi, rdi                 # (no-op; keep encoding simple)
    mov     rdi, rsi                 # dummy to avoid confusion
    # restore hi: hi = n
    mov     rdi, 0
    # NOTE: n is clobbered across queries, so re-load it each iteration.
    # We saved nothing in rdi yet, so instead we keep a copy of n in a
    # spare register from the start. To avoid callee-saved registers,
    # n is kept on the stack.
    push    rdi                      # align stack usage: save slot
    push    rdi
    mov     qword ptr [rsp], rdx     # (unused slot, keeps rsp aligned)
    mov     qword ptr [rsp + 8], rdi # dummy
    # -- simpler approach below overwrites this prologue; see real body --

    # Real body (the pushes above were replaced; unwind them and restart
    # with a clean implementation).
    add     rsp, 16

    # ---- clean implementation ----
    # Keep n in a spare caller-saved register: r12 would be callee-saved,
    # so instead push/pop rbx around the loop only once.

    push    rbx
    mov     rbx, rdi                 # rbx = n (persists across all queries)

.Louter:
    mov     r10, qword ptr [rcx + r9*8]   # key = keys[j]
    xor     r11d, r11d                    # lo = 0
    mov     rdi, rbx                      # hi = n

.Lsearch:
    cmp     r11, rdi
    jae     .Lfound                        # lo >= hi  ->  result = lo
    mov     rax, rdi
    sub     rax, r11
    shr     rax, 1
    add     rax, r11                       # mid = lo + (hi - lo) / 2
    cmp     qword ptr [rsi + rax*8], r10   # sorted[mid] vs key
    jge     .Lup                           # sorted[mid] >= key -> hi = mid
    lea     r11, [rax + 1]                 # else lo = mid + 1
    jmp     .Lsearch
.Lup:
    mov     rdi, rax                       # hi = mid
    jmp     .Lsearch

.Lfound:
    mov     qword ptr [r8 + r9*8], r11     # idx[j] = lo
    inc     r9
    cmp     r9, rdx
    jb      .Louter                        # while (j < q)

    pop     rbx
    ret

.Lquery_loop_end:
    .size lower_bound, . - lower_bound
