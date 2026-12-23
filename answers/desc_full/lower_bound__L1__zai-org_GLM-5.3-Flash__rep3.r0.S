# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V ABI: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#
# For each query t: idx[t] = smallest i in 0..n with (i == n or sorted[i] >= keys[t]).
# Implemented as a branchless-style binary search per query:
#   invariant: the answer lies in [base, base + len]
#   while len > 1:
#       half = len >> 1
#       if sorted[base + half - 1] < key: base += half
#       len -= half
#   answer = base + (sorted[base] < key ? 1 : 0)

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    push %r12
    push %r13
    push %r14

    xor  %r9d, %r9d             # t = 0
    test %rdx, %rdx             # defensive: q == 0
    je   .Ldone

.Lquery_loop:
    mov  (%rcx,%r9,8), %rax     # rax = key = keys[t]
    xor  %r10d, %r10d           # r10 = base = 0
    mov  %rdi, %r11             # r11 = len = n

.Lsearch:
    cmp  $1, %r11
    jbe  .Ltail                 # len <= 1 -> finalize
    mov  %r11, %r12
    shr  %r12                   # r12 = half = len >> 1
    lea  -1(%r10,%r12), %r13    # r13 = probe index = base + half - 1
    lea  (%r10,%r12,1), %r14    # r14 = candidate base' = base + half
    cmp  (%rsi,%r13,8), %rax    # flags from key - sorted[probe]
    cmovg %r14, %r10            # if sorted[probe] < key: base += half
    sub  %r12, %r11             # len -= half
    jmp  .Lsearch

.Ltail:                         # len == 1: answer is base or base+1
    xor  %r13d, %r13d
    cmp  (%rsi,%r10,8), %rax    # flags from key - sorted[base]
    setg %r13b                  # 1 if sorted[base] < key
    movzx %r13b, %r13d
    add  %r13, %r10
    mov  %r10, (%r8,%r9,8)      # idx[t] = result
    inc  %r9
    cmp  %rdx, %r9
    jb   .Lquery_loop

.Ldone:
    pop  %r14
    pop  %r13
    pop  %r12
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
