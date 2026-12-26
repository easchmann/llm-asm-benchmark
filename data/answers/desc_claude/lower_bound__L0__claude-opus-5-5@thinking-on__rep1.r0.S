    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq   %rbx
    testq   %rdx, %rdx
    jle     .Ldone

.Louter:
    movq    (%rcx), %r10            # key
    movq    %rsi, %rax              # base = sorted
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jle     .Lfinal

    .p2align 4
.Linner:
    movq    %r11, %r9
    shrq    $1, %r9                 # half = len / 2
    leaq    (%rax,%r9,8), %rbx      # base + half
    cmpq    %r10, (%rbx)            # base[half] < key ?
    cmovlq  %rbx, %rax              # if so base += half
    subq    %r9, %r11               # len -= half
    cmpq    $1, %r11
    jg      .Linner

.Lfinal:
    xorl    %ebx, %ebx
    cmpq    %r10, (%rax)            # *base < key ?
    setl    %bl
    subq    %rsi, %rax
    sarq    $3, %rax                # index of base
    addq    %rbx, %rax
    movq    %rax, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter

.Ldone:
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
