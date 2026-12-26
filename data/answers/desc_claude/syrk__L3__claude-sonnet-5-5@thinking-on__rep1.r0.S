    .text
    .globl syrk
    .type syrk, @function
# rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
syrk:
    xorq    %r8, %r8            # i = 0
    movq    %rcx, %r11          # r11 = pointer to row i of A
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9            # j = 0
    movq    %rcx, %rax          # rax = pointer to row j of A
.Lj:
    xorpd   %xmm2, %xmm2
    xorq    %r10, %r10          # k = 0
.Lk:
    cmpq    %rsi, %r10
    jge     .Lkd
    movsd   (%r11,%r10,8), %xmm3
    mulsd   (%rax,%r10,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r10
    jmp     .Lk
.Lkd:
    mulsd   %xmm0, %xmm2
    movsd   (%rdx,%r9,8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%r9,8)
    movq    %rsi, %r10
    shlq    $3, %r10
    addq    %r10, %rax          # next row j
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj                 # continue while j <= i
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r11          # next row i of A
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %rdx          # next row of C
    incq    %r8
    jmp     .Li
.Ldone:
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
