    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

.macro PCONS
    movsd   (%rsi), %xmm0
    movsd   8(%rsi), %xmm1
    movsd   16(%rsi), %xmm2
    movsd   24(%rsi), %xmm3
    movsd   32(%rsi), %xmm4
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .LHALF(%rip), %xmm6
    mulsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    addsd   48(%rsi), %xmm6
    movsd   %xmm0, (%rdi)
    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    movsd   %xmm7, 8(%rdi)
    movsd   %xmm7, (%rdx)
    movapd  %xmm0, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, 16(%rdi)
    movapd  %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, 24(%rdi)
    movsd   %xmm6, 32(%rdi)
    movapd  %xmm7, %xmm8
    mulsd   %xmm1, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, 8(%rdx)
    movapd  %xmm7, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, 16(%rdx)
    movapd  %xmm7, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, 24(%rdx)
    movapd  %xmm6, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm1, %xmm8
    movsd   %xmm8, 32(%rdx)
.endm

spark_faceflux:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $512, %rsp

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movq    %rdi, %r13
    movq    %rdx, %rbx
    movq    %rcx, %rbp
    movq    %r8, %r15
    leaq    168(%rsi), %r14
    movq    $-1, %r12

.Lcell:
    # ---------- flattening ----------
    movsd   .LONE(%rip), %xmm8
    leaq    -56(%r14), %rax
    movl    $3, %ecx
.Lflat:
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   .LABSMASK(%rip), %xmm0
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   .LABSMASK(%rip), %xmm1
    maxsd   .LE99(%rip), %xmm1
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    movsd   .LC085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    movsd   .LC085(%rip), %xmm6
    subsd   .LC075(%rip), %xmm6
    divsd   %xmm6, %xmm5
    minsd   .LONE(%rip), %xmm5
    xorpd   %xmm6, %xmm6
    maxsd   %xmm6, %xmm5
    movsd   64(%rax), %xmm6
    ucomisd -48(%rax), %xmm6
    jae     .Lflatnext
    movsd   .LC075(%rip), %xmm7
    subsd   %xmm4, %xmm7
    movsd   .LC075(%rip), %xmm9
    subsd   .LC025(%rip), %xmm9
    divsd   %xmm9, %xmm7
    minsd   .LONE(%rip), %xmm7
    maxsd   %xmm7, %xmm5
    minsd   %xmm5, %xmm8
.Lflatnext:
    addq    $56, %rax
    decl    %ecx
    jnz     .Lflat
    movsd   %xmm8, 32(%rsp)

    # ---------- reconstruction ----------
    xorl    %ecx, %ecx
    movq    %r14, %rax
.Lrec:
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm4
    # b1
    movapd  %xmm1, %xmm6
    addsd   %xmm1, %xmm6
    movapd  %xmm0, %xmm5
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC1312(%rip), %xmm5
    movsd   .LC4(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movsd   .LC3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    # b2
    movapd  %xmm2, %xmm7
    addsd   %xmm2, %xmm7
    movapd  %xmm1, %xmm6
    subsd   %xmm7, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    # b3
    movapd  %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    movapd  %xmm2, %xmm7
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .LC1312(%rip), %xmm7
    movsd   .LC3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   .LC4(%rip), %xmm9
    mulsd   %xmm3, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .LC025(%rip), %xmm8
    addsd   %xmm8, %xmm7
    # tau
    movapd  %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LABSMASK(%rip), %xmm8
    # c1, c2, c3
    addsd   .LE36(%rip), %xmm5
    movapd  %xmm8, %xmm9
    divsd   %xmm5, %xmm9
    movsd   .LONE(%rip), %xmm5
    addsd   %xmm9, %xmm5
    addsd   .LE36(%rip), %xmm6
    movapd  %xmm8, %xmm9
    divsd   %xmm6, %xmm9
    movsd   .LONE(%rip), %xmm6
    addsd   %xmm9, %xmm6
    addsd   .LE36(%rip), %xmm7
    movapd  %xmm8, %xmm9
    divsd   %xmm7, %xmm9
    movsd   .LONE(%rip), %xmm7
    addsd   %xmm9, %xmm7
    # right weights
    movsd   .LC01(%rip), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   .LC06(%rip), %xmm10
    mulsd   %xmm6, %xmm10
    movsd   .LC03(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movapd  %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12
    divsd   %xmm12, %xmm9
    divsd   %xmm12, %xmm10
    divsd   %xmm12, %xmm11
    # P1
    movapd  %xmm0, %xmm13
    addsd   %xmm0, %xmm13
    movsd   .LC7(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    subsd   %xmm14, %xmm13
    movsd   .LC11(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm9, %xmm13
    divsd   .LC6(%rip), %xmm13
    # P2
    movsd   .LC5(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    subsd   %xmm1, %xmm14
    movapd  %xmm3, %xmm15
    addsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14
    divsd   .LC6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    # P3
    movapd  %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    movsd   .LC5(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   .LC6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    # left weights
    movsd   .LC03(%rip), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   .LC06(%rip), %xmm10
    mulsd   %xmm6, %xmm10
    movsd   .LC01(%rip), %xmm11
    mulsd   %xmm7, %xmm11
    movapd  %xmm9, %xmm14
    addsd   %xmm10, %xmm14
    addsd   %xmm11, %xmm14
    divsd   %xmm14, %xmm9
    divsd   %xmm14, %xmm10
    divsd   %xmm14, %xmm11
    # Q1
    movsd   .LC5(%rip), %xmm12
    mulsd   %xmm1, %xmm12
    subsd   %xmm0, %xmm12
    movapd  %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm14, %xmm12
    mulsd   %xmm9, %xmm12
    divsd   .LC6(%rip), %xmm12
    # Q2
    movapd  %xmm1, %xmm14
    addsd   %xmm1, %xmm14
    movsd   .LC5(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm10, %xmm14
    divsd   .LC6(%rip), %xmm14
    addsd   %xmm14, %xmm12
    # Q3
    movsd   .LC11(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   .LC7(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm14
    movapd  %xmm4, %xmm15
    addsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   .LC6(%rip), %xmm14
    addsd   %xmm14, %xmm12
    # flattening
    movsd   32(%rsp), %xmm9
    mulsd   %xmm9, %xmm13
    mulsd   %xmm9, %xmm12
    movsd   .LONE(%rip), %xmm10
    subsd   %xmm9, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm13
    addsd   %xmm10, %xmm12
    # monotonicity
    movapd  %xmm13, %xmm14
    subsd   %xmm2, %xmm14
    movapd  %xmm2, %xmm15
    subsd   %xmm12, %xmm15
    mulsd   %xmm15, %xmm14
    xorpd   %xmm15, %xmm15
    ucomisd %xmm15, %xmm14
    ja      1f
    movapd  %xmm2, %xmm13
    movapd  %xmm2, %xmm12
1:
    movsd   %xmm13, 128(%rsp,%rcx,8)
    movsd   %xmm12, 192(%rsp,%rcx,8)
    addq    $8, %rax
    incq    %rcx
    cmpq    $7, %rcx
    jne     .Lrec

    # floors
    movsd   128(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   160(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   192(%rsp), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   224(%rsp), %xmm0
    maxsd   16(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)

    testq   %r12, %r12
    js      .Lskipface

    # ---------- Riemann flux, face f = r12 ----------
    xorpd   %xmm1, %xmm1
    movsd   0(%rsp), %xmm2
    movsd   64(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     1f
    ucomisd %xmm2, %xmm0
    jb      .Lzero
1:
    movsd   192(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     2f
    ucomisd %xmm2, %xmm0
    jb      .Lzero
2:
    movsd   96(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     3f
    ucomisd %xmm2, %xmm0
    jb      .Lzero
3:
    movsd   224(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     4f
    ucomisd %xmm2, %xmm0
    jb      .Lzero
4:
    leaq    64(%rsp), %rsi
    leaq    256(%rsp), %rdi
    leaq    352(%rsp), %rdx
    PCONS
    leaq    192(%rsp), %rsi
    leaq    304(%rsp), %rdi
    leaq    400(%rsp), %rdx
    PCONS

    movsd   104(%rsp), %xmm8
    mulsd   96(%rsp), %xmm8
    divsd   64(%rsp), %xmm8
    sqrtsd  %xmm8, %xmm8
    movsd   232(%rsp), %xmm9
    mulsd   224(%rsp), %xmm9
    divsd   192(%rsp), %xmm9
    sqrtsd  %xmm9, %xmm9
    movsd   72(%rsp), %xmm10
    subsd   %xmm8, %xmm10
    movsd   200(%rsp), %xmm11
    subsd   %xmm9, %xmm11
    minsd   %xmm11, %xmm10
    movsd   72(%rsp), %xmm11
    addsd   %xmm8, %xmm11
    movsd   200(%rsp), %xmm12
    addsd   %xmm9, %xmm12
    maxsd   %xmm12, %xmm11

    testq   %rbp, %rbp
    jz      .Lhllc
    cmpq    $0, (%rbx,%r12,8)
    jne     .Lhll
    cmpq    $0, 8(%rbx,%r12,8)
    jne     .Lhll
    jmp     .Lhllc

.Lhll:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    ja      .LcopyFL
    ucomisd %xmm11, %xmm0
    ja      .LcopyFR
    movapd  %xmm11, %xmm12
    mulsd   %xmm10, %xmm12
    movapd  %xmm11, %xmm13
    subsd   %xmm10, %xmm13
    xorl    %ecx, %ecx
1:
    movsd   352(%rsp,%rcx,8), %xmm0
    mulsd   %xmm11, %xmm0
    movsd   400(%rsp,%rcx,8), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    movsd   304(%rsp,%rcx,8), %xmm1
    subsd   256(%rsp,%rcx,8), %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, 448(%rsp,%rcx,8)
    incl    %ecx
    cmpl    $5, %ecx
    jne     1b
    jmp     .Lvisc

.Lhllc:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm10
    jae     .LcopyFL
    movsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    movsd   96(%rsp), %xmm2
    movsd   192(%rsp), %xmm3
    movsd   200(%rsp), %xmm4
    movsd   224(%rsp), %xmm5
    movapd  %xmm11, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm10, %xmm7
    subsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm4, %xmm8
    mulsd   %xmm6, %xmm8
    movapd  %xmm0, %xmm9
    mulsd   %xmm1, %xmm9
    mulsd   %xmm7, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm2, %xmm8
    subsd   %xmm5, %xmm8
    movapd  %xmm3, %xmm9
    mulsd   %xmm6, %xmm9
    movapd  %xmm0, %xmm12
    mulsd   %xmm7, %xmm12
    subsd   %xmm12, %xmm9
    divsd   %xmm9, %xmm8
    movapd  %xmm0, %xmm9
    mulsd   %xmm7, %xmm9
    movapd  %xmm8, %xmm12
    subsd   %xmm1, %xmm12
    mulsd   %xmm12, %xmm9
    addsd   %xmm2, %xmm9
    xorpd   %xmm12, %xmm12
    ucomisd %xmm12, %xmm8
    jae     .LKL
    ucomisd %xmm12, %xmm11
    jae     .LKR
    jmp     .LcopyFR
.LKL:
    leaq    64(%rsp), %rsi
    leaq    256(%rsp), %rdi
    leaq    352(%rsp), %rdx
    movapd  %xmm10, %xmm14
    jmp     .Lstar
.LKR:
    leaq    192(%rsp), %rsi
    leaq    304(%rsp), %rdi
    leaq    400(%rsp), %rdx
    movapd  %xmm11, %xmm14
.Lstar:
    movapd  %xmm14, %xmm15
    subsd   %xmm8, %xmm15
    movapd  %xmm14, %xmm0
    subsd   8(%rsi), %xmm0
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    divsd   %xmm15, %xmm1
    movapd  %xmm1, %xmm2
    mulsd   %xmm8, %xmm2
    movsd   (%rsi), %xmm3
    mulsd   16(%rsi), %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm15, %xmm3
    movsd   (%rsi), %xmm4
    mulsd   24(%rsi), %xmm4
    mulsd   %xmm0, %xmm4
    divsd   %xmm15, %xmm4
    movsd   32(%rdi), %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm15, %xmm5
    movapd  %xmm9, %xmm6
    mulsd   %xmm8, %xmm6
    movsd   32(%rsi), %xmm7
    mulsd   8(%rsi), %xmm7
    subsd   %xmm7, %xmm6
    divsd   %xmm15, %xmm6
    addsd   %xmm6, %xmm5

    subsd   (%rdi), %xmm1
    mulsd   %xmm14, %xmm1
    addsd   (%rdx), %xmm1
    movsd   %xmm1, 448(%rsp)
    subsd   8(%rdi), %xmm2
    mulsd   %xmm14, %xmm2
    addsd   8(%rdx), %xmm2
    movsd   %xmm2, 456(%rsp)
    subsd   16(%rdi), %xmm3
    mulsd   %xmm14, %xmm3
    addsd   16(%rdx), %xmm3
    movsd   %xmm3, 464(%rsp)
    subsd   24(%rdi), %xmm4
    mulsd   %xmm14, %xmm4
    addsd   24(%rdx), %xmm4
    movsd   %xmm4, 472(%rsp)
    subsd   32(%rdi), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   32(%rdx), %xmm5
    movsd   %xmm5, 480(%rsp)
    jmp     .Lvisc

.LcopyFL:
    movupd  352(%rsp), %xmm0
    movupd  368(%rsp), %xmm1
    movsd   384(%rsp), %xmm2
    movupd  %xmm0, 448(%rsp)
    movupd  %xmm1, 464(%rsp)
    movsd   %xmm2, 480(%rsp)
    jmp     .Lvisc
.LcopyFR:
    movupd  400(%rsp), %xmm0
    movupd  416(%rsp), %xmm1
    movsd   432(%rsp), %xmm2
    movupd  %xmm0, 448(%rsp)
    movupd  %xmm1, 464(%rsp)
    movsd   %xmm2, 480(%rsp)
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   %xmm0, 456(%rsp)
    movsd   %xmm0, 464(%rsp)
    movsd   %xmm0, 472(%rsp)
    movsd   %xmm0, 480(%rsp)

.Lvisc:
    movsd   8(%r14), %xmm0
    subsd   -48(%r14), %xmm0
    xorpd   .LSIGNMASK(%rip), %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm15
    mulsd   %xmm0, %xmm15

    movsd   -56(%r14), %xmm1
    movsd   -48(%r14), %xmm2
    movsd   -40(%r14), %xmm3
    movsd   -32(%r14), %xmm4
    movsd   (%r14), %xmm5
    movsd   8(%r14), %xmm6
    movsd   16(%r14), %xmm7
    movsd   24(%r14), %xmm8

    movapd  %xmm1, %xmm9
    subsd   %xmm5, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   448(%rsp), %xmm9
    movsd   %xmm9, (%r15)

    movapd  %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm6, %xmm10
    subsd   %xmm10, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   456(%rsp), %xmm9
    movsd   %xmm9, 8(%r15)

    movapd  %xmm1, %xmm9
    mulsd   %xmm3, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm7, %xmm10
    subsd   %xmm10, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   464(%rsp), %xmm9
    movsd   %xmm9, 16(%r15)

    movapd  %xmm1, %xmm9
    mulsd   %xmm4, %xmm9
    movapd  %xmm5, %xmm10
    mulsd   %xmm8, %xmm10
    subsd   %xmm10, %xmm9
    mulsd   %xmm15, %xmm9
    addsd   472(%rsp), %xmm9
    movsd   %xmm9, 24(%r15)

    movapd  %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   %xmm4, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm1, %xmm10
    mulsd   .LHALF(%rip), %xmm10
    mulsd   %xmm9, %xmm10
    addsd   -8(%r14), %xmm10

    movapd  %xmm6, %xmm9
    mulsd   %xmm6, %xmm9
    movapd  %xmm7, %xmm11
    mulsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm9
    movapd  %xmm8, %xmm11
    mulsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm9
    movapd  %xmm5, %xmm11
    mulsd   .LHALF(%rip), %xmm11
    mulsd   %xmm9, %xmm11
    addsd   48(%r14), %xmm11

    subsd   %xmm11, %xmm10
    mulsd   %xmm15, %xmm10
    addsd   480(%rsp), %xmm10
    movsd   %xmm10, 32(%r15)
    addq    $40, %r15

.Lskipface:
    movupd  128(%rsp), %xmm0
    movupd  144(%rsp), %xmm1
    movupd  160(%rsp), %xmm2
    movsd   176(%rsp), %xmm3
    movupd  %xmm0, 64(%rsp)
    movupd  %xmm1, 80(%rsp)
    movupd  %xmm2, 96(%rsp)
    movsd   %xmm3, 112(%rsp)

    incq    %r12
    addq    $56, %r14
    cmpq    %r13, %r12
    jle     .Lcell

    addq    $512, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
.LABSMASK:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNMASK: .quad 0x8000000000000000, 0x8000000000000000
    .balign 8
.LONE:   .double 1.0
.LHALF:  .double 0.5
.LC025:  .double 0.25
.LC075:  .double 0.75
.LC085:  .double 0.85
.LE99:   .double 1e-99
.LE36:   .double 1e-36
.LC1312: .double 1.08333333333333333333333333
.LC01:   .double 0.1
.LC03:   .double 0.3
.LC06:   .double 0.6
.LC3:    .double 3.0
.LC4:    .double 4.0
.LC5:    .double 5.0
.LC6:    .double 6.0
.LC7:    .double 7.0
.LC11:   .double 11.0

    .section .note.GNU-stack,"",@progbits
