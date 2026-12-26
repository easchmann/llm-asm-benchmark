    .text
    .globl syrk
    .type syrk, @function
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    xorq    %r8, %r8                # i = 0
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %rax     # rowi = A + i*m
    movq    %rcx, %r11              # rowj = A
    xorq    %r9, %r9                # j = 0
.Lj:
    cmpq    %r8, %r9
    jg      .Lnexti
    xorpd   %xmm2, %xmm2
    xorq    %r10, %r10              # k = 0
.Lk:
    cmpq    %rsi, %r10
    jge     .Lkdone
    movsd   (%rax,%r10,8), %xmm3
    mulsd   (%r11,%r10,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r10
    jmp     .Lk
.Lkdone:
    mulsd   %xmm0, %xmm2            # alpha * sum
    movq    %r8, %r10
    imulq   %rdi, %r10
    addq    %r9, %r10               # i*n + j
    movsd   (%rdx,%r10,8), %xmm3
    mulsd   %xmm1, %xmm3            # beta * C
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx,%r10,8)
    leaq    (%r11,%rsi,8), %r11     # next row of A for j+1
    incq    %r9
    jmp     .Lj
.Lnexti:
    incq    %r8
    jmp     .Li
.Ldone:
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
