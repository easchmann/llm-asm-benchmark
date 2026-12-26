# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in [0, q):
#   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
#
# Implementation: per query, a branchless binary search.
#   base = 0, count = n
#   while count > 0:
#       step = count / 2
#       if sorted[base + step] < key:
#           base = base + step + 1
#           count = count - step - 1
#       else:
#           count = step
#   result = base
#
# Register usage (System V ABI):
#   args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Callee-saved (pushed/popped):
#   rbx = sorted pointer
#   rbp = running keys pointer
#   r12 = running idx output pointer
#   r13 = n
#   r14 = remaining query count
#   r15 = current key
#
# Scratch inside loops:
#   r10 = base (byte offset into sorted)
#   r11 = count (elements remaining in search window)
#   rax = step, rcx = candidate value, rdx = address/temp, rsi = alt count, r8 = alt base

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push   rbx
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15

    mov    rbx, rsi               # rbx = sorted
    mov    rbp, rcx               # rbp = keys
    mov    r12, r8                # r12 = idx
    mov    r13, rdi               # r13 = n
    mov    r14, rdx               # r14 = q

.Lquery_loop:
    mov    r15, [rbp]             # r15 = key of current query
    add    rbp, 8
    xor    r10d, r10d             # base = 0 (byte offset)
    mov    r11, r13               # count = n

.Lsearch:
    mov    rax, r11
    shr    rax, 1                 # rax = step = count >> 1
    lea    rdx, [r10 + rax*8]     # rdx = mid byte offset = base + step*8
    lea    r8,  [rdx + 8]         # r8 = mid + 1 byte offset (candidate base)
    add    rdx, rbx               # rdx = &sorted[base + step]
    mov    rcx, [rdx]             # rcx = sorted[base + step]
    cmp    rcx, r15               # compare value with key

    # alternate count if value < key: count - step - 1
    mov    rsi, r11
    sub    rsi, rax
    dec    rsi

    cmovl  r10, r8                # value < key  -> base = mid + 1
    cmovl  r11, rsi               # value < key  -> count = count - step - 1
    cmovge r11, rax               # value >= key -> count = step

    test   r11, r11
    jnz    .Lsearch

    shr    r10, 3                 # byte offset -> element index
    mov    [r12], r10
    add    r12, 8
    dec    r14
    jnz    .Lquery_loop

    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret
    .size lower_bound, . - lower_bound
