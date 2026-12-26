    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    /* Spill the scalar FP arguments. */
    movsd   %xmm0, -48(%rbp)        /* alpha */
    movsd   %xmm1, -56(%rbp)        /* beta  */

    movq    %rdi, %r12              /* r12 = n */
    movq    %rsi, %r13              /* r13 = A base */
    movq    %r12, %rbx
    shlq    $3, %rbx                /* rbx = row stride S = 8*n */

    /*
     * Phase 1: A = A + u1*v1^T + u2*v2^T
     *
     * r14 = current u1 element
     * r15 = current u2 element
     * r10 = current A row base
     * r11 = rows remaining
     */
    movq    %rdx, %r14
    movq    %r8, %r15
    movq    %r13, %r10
    movq    %r12, %r11

.Lphase1_row:
    vbroadcastsd (%r14), %ymm4
    vbroadcastsd (%r15), %ymm5

    movq    %r10, %rax              /* current A element */
    movq    %rcx, %rdx              /* current v1 element */
    movq    %r9, %rsi               /* current v2 element */
    movq    %r12, %rdi              /* columns remaining */

.Lphase1_vector_test:
    cmpq    $4, %rdi
    jb      .Lphase1_tail_test

    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmovupd (%rsi), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)

    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rdi
    jmp     .Lphase1_vector_test

.Lphase1_tail_test:
    testq   %rdi, %rdi
    jz      .Lphase1_row_done

.Lphase1_tail:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rdi
    jne     .Lphase1_tail

.Lphase1_row_done:
    addq    %rbx, %r10
    addq    $8, %r14
    addq    $8, %r15
    decq    %r11
    jne     .Lphase1_row

    /*
     * Phase 2: x = x + beta*A^T*y + z
     *
     * r14 = x base
     * r15 = y base
     * r9  = z base
     * r8  = N4 = n rounded down to a multiple of four
     * r10 = output column index i
     */
    movq    24(%rbp), %r14
    movq    32(%rbp), %r15
    movq    40(%rbp), %r9

    movq    %r12, %r8
    andq    $-4, %r8
    vbroadcastsd -56(%rbp), %ymm6

    xorl    %r10d, %r10d
    testq   %r8, %r8
    jz      .Lphase2_scalar_start

.Lphase2_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r13,%r10,8), %rax     /* &A[0*n+i] */
    movq    %r15, %rdx              /* y cursor */
    movq    %r12, %rcx              /* matrix rows remaining */

.Lphase2_inner:
    vmovupd (%rax), %ymm1
    vbroadcastsd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %rbx, %rax
    addq    $8, %rdx
    decq    %rcx
    jne     .Lphase2_inner

    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd (%r14,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r9,%r10,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)

    addq    $4, %r10
    cmpq    %r8, %r10
    jne     .Lphase2_vector

.Lphase2_scalar_start:
    cmpq    %r12, %r10
    je      .Lphase3_setup

.Lphase2_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r13,%r10,8), %rax
    movq    %r15, %rdx
    movq    %r12, %rcx

.Lphase2_scalar_inner:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %rbx, %rax
    addq    $8, %rdx
    decq    %rcx
    jne     .Lphase2_scalar_inner

    vmulsd  -56(%rbp), %xmm0, %xmm0
    vmovsd  (%r14,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r9,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r10,8)

    incq    %r10
    cmpq    %r12, %r10
    jne     .Lphase2_scalar

    /*
     * Phase 3: w = w + alpha*A*x
     *
     * r14 remains the x base.
     * r15 = current w element
     * r10 = current A row base
     * r11 = rows remaining
     * r8  = N4
     * r9  = scalar tail length R
     */
.Lphase3_setup:
    movq    16(%rbp), %r15
    movq    %r13, %r10
    movq    %r12, %r11
    movq    %r12, %r9
    subq    %r8, %r9

.Lphase3_row:
    movq    %r10, %rax              /* A cursor */
    movq    %r14, %rdx              /* x cursor */
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r8, %rdi
    testq   %rdi, %rdi
    jz      .Lphase3_reduce

.Lphase3_vector:
    vmovupd (%rax), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rdi
    jne     .Lphase3_vector

.Lphase3_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    %r9, %rdi
    testq   %rdi, %rdi
    jz      .Lphase3_dot_done

.Lphase3_tail:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax
    addq    $8, %rdx
    decq    %rdi
    jne     .Lphase3_tail

.Lphase3_dot_done:
    vmulsd  -48(%rbp), %xmm0, %xmm0
    vaddsd  (%r15), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)

    addq    %rbx, %r10
    addq    $8, %r15
    decq    %r11
    jne     .Lphase3_row

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
