# syrk.S -- lower-triangular SYRK
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
# C(i,j) := alpha * sum_k A(i,k)*A(j,k) + beta * C(i,j)   for j <= i  (row-major)
#
# System V AMD64: n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx.
#
# Vectorized with AVX (unaligned ymm loads) + scalar tails. No calls.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp               /* our local area */

    movq    %rdi, -8(%rbp)          /* n      */
    movq    %rsi, -16(%rbp)         /* m      */
    movq    %rdx, -24(%rbp)         /* C      */
    movq    %rcx, -32(%rbp)         /* A      */
    movsd   %xmm0, -40(%rbp)        /* alpha  */
    movsd   %xmm1, -48(%rbp)        /* beta   */

    xorq    %r12, %r12              /* i = 0  */

.Lrow:
    movq    -8(%rbp), %rax          /* n      */
    cmpq    %rax, %r12
    jge     .Ldone

    /* r14 = &C[i][0] */
    movq    -24(%rbp), %r14
    movq    %r12, %rax
    imulq   -8(%rbp), %rax          /* i*n    */
    salq    $3, %rax
    addq    %rax, %r14

    /* ---- C[i][0..i] *= beta ---- */
    leaq    1(%r12), %r15           /* len = i+1 */
    vbroadcastsd -48(%rbp), %ymm4   /* beta in all lanes */
    movq    %r15, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lbscl

.Lbvec:
    vmovupd (%r14), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14)
    addq    $32, %r14
    decq    %rax
    jnz     .Lbvec

.Lbscl:
    movq    %r15, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lbsdone
    movsd   -48(%rbp), %xmm0
.Lbtail:
    movsd   (%r14), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r14
    decq    %rax
    jnz     .Lbtail

.Lbsdone:
    /* r14 = &C[i][0] again (r14 was advanced above) */
    movq    -24(%rbp), %r14
    movq    %r12, %rax
    imulq   -8(%rbp), %rax
    salq    $3, %rax
    addq    %rax, %r14

    /* r13 = &A[i][0] */
    movq    -32(%rbp), %r13
    movq    %r12, %rax
    imulq   -16(%rbp), %rax         /* i*m    */
    salq    $3, %rax
    addq    %rax, %r13

    xorq    %rbx, %rbx              /* j = 0  */

.Ljloop:
    cmpq    %r12, %rbx
    jg      .Lrownext               /* next i */

    /* r10 = &A[j][0] */
    movq    -32(%rbp), %r10
    movq    %rbx, %rax
    imulq   -16(%rbp), %rax         /* j*m    */
    salq    $3, %rax
    addq    %rax, %r10

    movq    %r13, %r8               /* r8 = &A[i][0] */

    /* ---- dot = sum over k of A[i][k]*A[j][k], length m ---- */
    movq    -16(%rbp), %rcx         /* m      */
    vpxor   %ymm3, %ymm3, %ymm3
    movq    %rcx, %rax
    shrq    $2, %rax                /* 4-wide steps */
    testq   %rax, %rax
    jz      .Ldscalar

.Ldvec:
    vmovupd (%r8), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $32, %r8
    addq    $32, %r10
    decq    %rax
    jnz     .Ldvec

    vextractf128 $1, %ymm3, %xmm2
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = partial sum */
    jmp     .Ldtail

.Ldscalar:
    vpxor   %xmm2, %xmm2, %xmm2

.Ldtail:
    movq    %rcx, %rax
    andq    $3, %rax                /* tail elements */
    testq   %rax, %rax
    jz      .Lddone
.Ldtloop:
    movsd   (%r8), %xmm0
    movsd   (%r10), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    addq    $8, %r8
    addq    $8, %r10
    decq    %rax
    jnz     .Ldtloop

.Lddone:
    /* C[i][j] += alpha * dot        */
    movsd   -40(%rbp), %xmm0        /* alpha */
    mulsd   %xmm2, %xmm0
    leaq    (%r14, %rbx, 8), %r11   /* &C[i][j] */
    movsd   (%r11), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)

    incq    %rbx
    jmp     .Ljloop

.Lrownext:
    incq    %r12
    jmp     .Lrow

.Ldone:
    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
