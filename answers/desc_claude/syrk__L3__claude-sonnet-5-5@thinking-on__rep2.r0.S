    .text
    .globl syrk
    .type syrk, @function
syrk:
    # rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
    xorq    %r8, %r8                # i = 0
.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %r8, %r11
    imulq   %rsi, %r11
    leaq    (%rcx,%r11,8), %r11     # r11 = &A[i][0]
    movq    %rcx, %rax              # rax = &A[0][0] (row j)
    xorq    %r9, %r9                # j = 0
.Lj_loop:
    cmpq    %r8, %r9
    jg      .Lj_done
    xorpd   %xmm2, %xmm2
    xorq    %r10, %r10              # k = 0
.Lk_loop:
    cmpq    %rsi, %r10
    jge     .Lk_done
    movsd   (%r11,%r10,8), %xmm3
    mulsd   (%rax,%r10,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r10
    jmp     .Lk_loop
.Lk_done:
    mulsd   %xmm0, %xmm2
    movsd   (%rdx,%r9,8), %xmm4
    mulsd   %xmm1, %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx,%r9,8)
    leaq    (%rax,%rsi,8), %rax     # next row of A
    incq    %r9
    jmp     .Lj_loop
.Lj_done:
    leaq    (%rdx,%rdi,8), %rdx     # next row of C
    incq    %r8
    jmp     .Li_loop
.Ldone:
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
