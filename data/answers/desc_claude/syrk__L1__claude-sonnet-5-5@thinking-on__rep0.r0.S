    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    movq    %rcx, %r10              # r10 = A base
    xorq    %r8, %r8                # i = 0
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9                # j = 0
    movq    %r10, %rax              # rax = &A[j][0]
.Lj:
    cmpq    %r8, %r9
    jg      .Lnexti
    xorpd   %xmm2, %xmm2
    xorq    %r11, %r11              # k = 0
.Lk:
    cmpq    %rsi, %r11
    jge     .Lkdone
    movsd   (%rcx,%r11,8), %xmm3
    mulsd   (%rax,%r11,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r11
    jmp     .Lk
.Lkdone:
    mulsd   %xmm0, %xmm2            # alpha * sum
    movsd   (%rdx,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3            # beta * C
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%r9,8)
    leaq    (%rax,%rsi,8), %rax     # next row of A for j
    incq    %r9
    jmp     .Lj
.Lnexti:
    leaq    (%rcx,%rsi,8), %rcx     # next row Ai
    leaq    (%rdx,%rdi,8), %rdx     # next row of C
    incq    %r8
    jmp     .Li
.Ldone:
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
