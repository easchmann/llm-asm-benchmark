    .text
    .globl dot
    .type dot, @function
dot:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3
    xorq    %rax, %rax              # index i

    movq    %rdi, %rcx
    andq    $-8, %rcx               # n rounded down to a multiple of 8
    jz      .Lpair

.Lloop8:
    movupd  (%rsi,%rax,8), %xmm4
    movupd  16(%rsi,%rax,8), %xmm5
    movupd  32(%rsi,%rax,8), %xmm6
    movupd  48(%rsi,%rax,8), %xmm7
    movupd  (%rdx,%rax,8), %xmm8
    movupd  16(%rdx,%rax,8), %xmm9
    movupd  32(%rdx,%rax,8), %xmm10
    movupd  48(%rdx,%rax,8), %xmm11
    mulpd   %xmm8, %xmm4
    mulpd   %xmm9, %xmm5
    mulpd   %xmm10, %xmm6
    mulpd   %xmm11, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lloop8

.Lpair:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    movq    %rdi, %rcx
    andq    $-2, %rcx               # n rounded down to a multiple of 2
.Lloop2:
    cmpq    %rcx, %rax
    jae     .Ltail
    movupd  (%rsi,%rax,8), %xmm4
    movupd  (%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0
    addq    $2, %rax
    jmp     .Lloop2

.Ltail:
    # horizontal sum of xmm0
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    cmpq    %rdi, %rax
    jae     .Ldone
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm0
.Ldone:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
