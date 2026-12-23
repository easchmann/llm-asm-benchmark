    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    pushq   %r12
    xorl    %r9d, %r9d              # t = 0
    .p2align 4
.Louter:
    movq    (%rcx,%r9,8), %r10      # key = keys[t]
    movq    %rsi, %rax              # base = sorted
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jbe     .Ltail
    .p2align 4
.Linner:
    movq    %r11, %rbx
    shrq    $1, %rbx                # half = len / 2
    leaq    (%rax,%rbx,8), %r12     # cand = base + half
    cmpq    %r10, (%r12)            # base[half] < key ?
    cmovlq  %r12, %rax              # if so, base = cand
    subq    %rbx, %r11              # len -= half
    cmpq    $1, %r11
    ja      .Linner
.Ltail:
    xorl    %ebx, %ebx
    cmpq    %r10, (%rax)            # base[0] < key ?
    setl    %bl
    subq    %rsi, %rax
    sarq    $3, %rax                # index of base
    addq    %rbx, %rax
    movq    %rax, (%r8,%r9,8)       # idx[t] = result
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Louter

    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
