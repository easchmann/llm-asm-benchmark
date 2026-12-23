    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    .p2align 4
.Lkey_loop:
    movq    (%rcx), %rax            # key
    movq    %rsi, %r10              # base pointer
    movq    %rdi, %r11              # len
    cmpq    $1, %r11
    jbe     .Lfinish
    .p2align 4
.Lsearch:
    movq    %r11, %r9
    shrq    $1, %r9                 # half = len / 2
    leaq    (%r10,%r9,8), %rbx      # candidate = base + half
    cmpq    %rax, (%rbx)            # base[half] < key ?
    cmovlq  %rbx, %r10              # if so, base = candidate
    subq    %r9, %r11               # len -= half
    cmpq    $1, %r11
    ja      .Lsearch
.Lfinish:
    xorl    %r9d, %r9d
    cmpq    %rax, (%r10)            # *base < key ?
    setl    %r9b
    subq    %rsi, %r10
    sarq    $3, %r10                # index of base
    addq    %r9, %r10
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
