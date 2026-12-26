    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    pushq   %r12
    xorl    %r9d, %r9d              # t = 0
.Lquery:
    movq    (%rcx,%r9,8), %rax      # key = keys[t]
    movq    %rsi, %r10              # base = sorted
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jbe     .Lfinish
.Linner:
    movq    %r11, %rbx
    shrq    $1, %rbx                # half = len / 2
    leaq    (%r10,%rbx,8), %r12     # cand = base + half
    cmpq    %rax, (%r12)            # base[half] - key
    cmovlq  %r12, %r10              # if base[half] < key: base = cand
    subq    %rbx, %r11              # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Lfinish:
    xorl    %ebx, %ebx
    cmpq    %rax, (%r10)            # base[0] - key
    setl    %bl                     # bl = (base[0] < key)
    subq    %rsi, %r10
    sarq    $3, %r10                # index of base
    addq    %rbx, %r10
    movq    %r10, (%r8,%r9,8)       # idx[t] = result
    incq    %r9
    cmpq    %rdx, %r9
    jb      .Lquery

    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
