.text
.globl mm2
.type mm2, @function
.p2align 4
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    /* Callee-saved register allocation:
       r12 = ni, r13 = nj, r14 = nk, rbx = tmp. */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r15, -48(%rbp)       /* Save nl while r15 is used as a stride. */
    movq    %r8, %rbx

    /* r9 already holds A. */
    movq    16(%rbp), %r10        /* B */
    movq    24(%rbp), %r11        /* C */

    vmovapd %xmm0, %xmm14         /* alpha */
    vbroadcastsd %xmm1, %ymm15    /* beta in all four lanes */

    /*
     * First product:
     * tmp[i,j] = sum_k (alpha * A[i,k]) * B[k,j].
     *
     * r9  = current A row
     * rdx = current tmp row
     * r15 = nj * 8, both the B row stride and tmp row size
     */
    movq    %r13, %r15
    shlq    $3, %r15
    movq    %rbx, %rdx
    xorl    %r8d, %r8d            /* i */

.Lp1_row:
    xorl    %esi, %esi            /* j */

.Lp1_j16_test:
    leaq    16(%rsi), %rax
    cmpq    %r13, %rax
    jg      .Lp1_j4_test

    /* Sixteen columns at once, using four independent accumulators. */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    movq    %r9, %rdi             /* A[i,0] */
    leaq    (%r10,%rsi,8), %rax   /* &B[0,j] */
    xorl    %ecx, %ecx            /* k */

.Lp1_k16:
    vmulsd  (%rdi), %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm13

    vmulpd  0(%rax), %ymm13, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmulpd  32(%rax), %ymm13, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmulpd  64(%rax), %ymm13, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  96(%rax), %ymm13, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $8, %rdi
    addq    %r15, %rax
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k16

    vmovupd %ymm4, 0(%rdx,%rsi,8)
    vmovupd %ymm5, 32(%rdx,%rsi,8)
    vmovupd %ymm6, 64(%rdx,%rsi,8)
    vmovupd %ymm7, 96(%rdx,%rsi,8)

    addq    $16, %rsi
    jmp     .Lp1_j16_test

.Lp1_j4_test:
    leaq    4(%rsi), %rax
    cmpq    %r13, %rax
    jg      .Lp1_scalar_test

    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %r9, %rdi
    leaq    (%r10,%rsi,8), %rax
    xorl    %ecx, %ecx

.Lp1_k4:
    vmulsd  (%rdi), %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm13
    vmulpd  (%rax), %ymm13, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $8, %rdi
    addq    %r15, %rax
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k4

    vmovupd %ymm4, (%rdx,%rsi,8)
    addq    $4, %rsi
    jmp     .Lp1_j4_test

.Lp1_scalar_test:
    cmpq    %r13, %rsi
    jge     .Lp1_row_done

    vxorpd  %xmm4, %xmm4, %xmm4
    movq    %r9, %rdi
    leaq    (%r10,%rsi,8), %rax
    xorl    %ecx, %ecx

.Lp1_k1:
    vmulsd  (%rdi), %xmm14, %xmm13
    vmulsd  (%rax), %xmm13, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %rdi
    addq    %r15, %rax
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lp1_k1

    vmovsd  %xmm4, (%rdx,%rsi,8)
    incq    %rsi
    jmp     .Lp1_scalar_test

.Lp1_row_done:
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %r9             /* Next A row. */
    addq    %r15, %rdx            /* Next tmp row. */
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lp1_row

    /*
     * Second product:
     * D[i,j] = beta * D[i,j] + sum_k tmp[i,k] * C[k,j].
     *
     * r9  = current D row
     * rdx = current tmp row
     * r14 = nl * 8, the C and D row strides
     * r10 = nj * 8, the tmp row stride
     */
    movq    -48(%rbp), %r15       /* nl */
    movq    32(%rbp), %r9         /* D */
    movq    %rbx, %rdx
    movq    %r15, %r14
    shlq    $3, %r14
    movq    %r13, %r10
    shlq    $3, %r10
    xorl    %r8d, %r8d            /* i */

.Lp2_row:
    xorl    %esi, %esi            /* j */

.Lp2_j16_test:
    leaq    16(%rsi), %rax
    cmpq    %r15, %rax
    jg      .Lp2_j4_test

    /* Scale the initial D values before starting the dot products. */
    vmulpd  0(%r9,%rsi,8), %ymm15, %ymm4
    vmulpd  32(%r9,%rsi,8), %ymm15, %ymm5
    vmulpd  64(%r9,%rsi,8), %ymm15, %ymm6
    vmulpd  96(%r9,%rsi,8), %ymm15, %ymm7

    movq    %rdx, %rdi            /* tmp[i,0] */
    leaq    (%r11,%rsi,8), %rax   /* &C[0,j] */
    xorl    %ecx, %ecx            /* k */

.Lp2_k16:
    vbroadcastsd (%rdi), %ymm13

    vmulpd  0(%rax), %ymm13, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmulpd  32(%rax), %ymm13, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmulpd  64(%rax), %ymm13, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  96(%rax), %ymm13, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $8, %rdi
    addq    %r14, %rax
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp2_k16

    vmovupd %ymm4, 0(%r9,%rsi,8)
    vmovupd %ymm5, 32(%r9,%rsi,8)
    vmovupd %ymm6, 64(%r9,%rsi,8)
    vmovupd %ymm7, 96(%r9,%rsi,8)

    addq    $16, %rsi
    jmp     .Lp2_j16_test

.Lp2_j4_test:
    leaq    4(%rsi), %rax
    cmpq    %r15, %rax
    jg      .Lp2_scalar_test

    vmulpd  (%r9,%rsi,8), %ymm15, %ymm4
    movq    %rdx, %rdi
    leaq    (%r11,%rsi,8), %rax
    xorl    %ecx, %ecx

.Lp2_k4:
    vbroadcastsd (%rdi), %ymm13
    vmulpd  (%rax), %ymm13, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $8, %rdi
    addq    %r14, %rax
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp2_k4

    vmovupd %ymm4, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lp2_j4_test

.Lp2_scalar_test:
    cmpq    %r15, %rsi
    jge     .Lp2_row_done

    vmulsd  (%r9,%rsi,8), %xmm15, %xmm4
    movq    %rdx, %rdi
    leaq    (%r11,%rsi,8), %rax
    xorl    %ecx, %ecx

.Lp2_k1:
    vmovsd  (%rdi), %xmm13
    vmulsd  (%rax), %xmm13, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    addq    $8, %rdi
    addq    %r14, %rax
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lp2_k1

    vmovsd  %xmm4, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lp2_scalar_test

.Lp2_row_done:
    addq    %r14, %r9             /* Next D row. */
    addq    %r10, %rdx            /* Next tmp row. */
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lp2_row

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
