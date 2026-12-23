# syrk.S -- lower-triangular SYRK
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
#
# C(i,j) := alpha * sum_k A(i,k)*A(j,k) + beta * C(i,j)   for j <= i  (row-major)
#
# System V AMD64: n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx.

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
    /* Keep rsp 16-byte aligned: 6 pushes = 48 bytes -> aligned already */

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r15              /* m */
    movq    %rdx, %r13              /* C */
    movq    %rcx, %r14              /* A */
    movsd   %xmm0, %xmm12           /* alpha (keep in xmm) */
    movsd   %xmm1, %xmm13           /* beta  (keep in xmm) */

    /* Broadcast beta into ymm14 and alpha into ymm15 */
    vbroadcastsd %xmm13, %ymm14    /* beta  */
    vbroadcastsd %xmm12, %ymm15    /* alpha */

    xorq    %rbx, %rbx              /* i = 0 */

.Lrow:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* rbp2 (use rdx? no) -- base of row i of C: C + i*n*8 */
    movq    %rbx, %rax
    imulq   %r12, %rax              /* i*n */
    leaq    (%r13, %rax, 8), %r8    /* r8 = &C[i][0] */

    /* r9 = &A[i][0] */
    movq    %rbx, %rax
    imulq   %r15, %rax              /* i*m */
    leaq    (%r14, %rax, 8), %r9    /* r9 = &A[i][0] */

    /* ---- C[i][0..i] *= beta ---- */
    leaq    1(%rbx), %rdx           /* len = i+1 */
    movq    %rdx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lbscl

.Lbvec:
    vmovupd (%r8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     .Lbvec

.Lbscl:
    movq    %rdx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lbsdone

.Lbtail:
    movsd   (%r8), %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     .Lbtail

.Lbsdone:
    /* reset r8 = &C[i][0] */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %r8

    /* ---- j loop: 0 .. i ---- */
    xorq    %rsi, %rsi              /* j = 0 */

.Ljloop:
    cmpq    %rbx, %rsi
    jg      .Lrownext

    /* rdi2 = &A[j][0] (use r10) */
    movq    %rsi, %rax
    imulq   %r15, %rax
    leaq    (%r14, %rax, 8), %r10   /* r10 = &A[j][0] */

    /* compute dot product over k = 0..m-1 */
    movq    %r9, %rcx               /* rcx = &A[i][0] */
    vpxor   %ymm3, %ymm3, %ymm3     /* acc = 0 */
    movq    %r15, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Ldscalar

.Ldvec:
    vmovupd (%rcx), %ymm0
    vmovupd (%r10), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    addq    $32, %rcx
    addq    $32, %r10
    decq    %rax
    jnz     .Ldvec

    vextractf128 $1, %ymm3, %xmm2
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* xmm2[0] = full sum */
    jmp     .Ldtail

.Ldscalar:
    vpxor   %xmm2, %xmm2, %xmm2

.Ldtail:
    movq    %r15, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lddone

.Ldtloop:
    movsd   (%rcx), %xmm0
    movsd   (%r10), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    addq    $8, %rcx
    addq    $8, %r10
    decq    %rax
    jnz     .Ldtloop

.Lddone:
    /* C[i][j] += alpha * dot */
    mulsd   %xmm12, %xmm2           /* rho = alpha*dot */
    leaq    (%r8, %rsi, 8), %r11    /* &C[i][j] */
    movsd   (%r11), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r11)

    incq    %rsi
    jmp     .Ljloop

.Lrownext:
    incq    %rbx
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
