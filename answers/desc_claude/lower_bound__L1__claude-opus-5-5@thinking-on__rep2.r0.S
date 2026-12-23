    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    leaq    (%rcx,%rdx,8), %rdx        # rdx = end of keys
    subq    %rcx, %r8                  # r8 = idx - keys (byte offset)

.Lquery:
    movq    (%rcx), %rax               # key
    xorl    %r10d, %r10d               # base = 0
    movq    %rdi, %r11                 # len = n
    cmpq    $1, %r11
    jle     .Lfinish

.Lloop:
    movq    %r11, %r9
    shrq    $1, %r9                    # half = len / 2
    leaq    (%r10,%r9), %rbx           # cand = base + half
    cmpq    %rax, -8(%rsi,%rbx,8)      # sorted[base+half-1] < key ?
    cmovlq  %rbx, %r10                 # if so, base = cand
    subq    %r9, %r11                  # len -= half
    cmpq    $1, %r11
    jg      .Lloop

.Lfinish:
    leaq    1(%r10), %rbx
    cmpq    %rax, (%rsi,%r10,8)        # sorted[base] < key ?
    cmovlq  %rbx, %r10
    movq    %r10, (%rcx,%r8)           # idx[t] = base
    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jb      .Lquery

    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
