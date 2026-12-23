/* call-id: 973048 */
/* 2mm:  D = alpha*A*B*C + beta*D
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Integer/pointer args:  ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9,
 *                        B=8(%rsp), C=16(%rsp), D=24(%rsp)   (at entry)
 * FP args:               alpha=xmm0, beta=xmm1
 *
 * Phase 1:  tmp[i][j] = sum_k ((alpha*A[i][k]) * B[k][j])
 * Phase 2:  D[i][l]   = beta*D[i][l] + sum_j (tmp[i][j] * C[j][l])
 *
 * Both phases keep the accumulators of a block of output columns in
 * registers (16 / 4 / 1 wide) and stream the reduction dimension, so the
 * output row is written only once.  Only SSE2/AVX/AVX2 is used (no FMA,
 * no AVX-512).
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* stack args: entry offsets +8/+16/+24, now +112 more */
    movq    120(%rsp), %r10          /* B */
    movq    128(%rsp), %r11          /* C */
    movq    136(%rsp), %rax          /* D */

    movq    %rdi, 0(%rsp)            /* ni  */
    movq    %rcx, 8(%rsp)            /* nl  */
    movq    %r11, 16(%rsp)           /* C   */
    movq    %rax, 24(%rsp)           /* D   */
    movq    %r8,  32(%rsp)           /* tmp */

    vbroadcastsd %xmm0, %ymm0        /* alpha (kept through phase 1) */
    vbroadcastsd %xmm1, %ymm1        /* beta  (kept through phase 1) */

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r12               /* i counter */
    movq    %rsi, %r13               /* nj        */
    movq    %rdx, %r14               /* nk        */
    movq    %r9,  %r15               /* A row ptr */
    movq    %r10, %rbx               /* B base    */
    movq    %r8,  %rbp               /* tmp row   */

/* ---------------------------------------------------------------- */
/* Phase 1:  tmp = alpha * A * B                                     */
/* ---------------------------------------------------------------- */
.LP1_i:
    movq    %r13, %rcx               /* remaining columns (j) */
    movq    %rbp, %rdx               /* dst in tmp row        */
    movq    %rbx, %rsi               /* B column-block base   */

.LP1_b16:
    cmpq    $16, %rcx
    jl      .LP1_b4
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    movq    %r14, %r9                /* k counter */
    movq    %r15, %rdi               /* &A[i][0]  */
    movq    %rsi, %r8                /* &B[0][j0] */
.LP1_k16:
    vbroadcastsd (%rdi), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3      /* s = alpha*A[i][k] */
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd 64(%r8), %ymm10
    vmovupd 96(%r8), %ymm11
    vmulpd  %ymm3, %ymm8, %ymm8
    vmulpd  %ymm3, %ymm9, %ymm9
    vmulpd  %ymm3, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm11, %ymm11
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm11, %ymm7, %ymm7
    addq    $8, %rdi
    leaq    (%r8,%r13,8), %r8        /* next B row */
    decq    %r9
    jnz     .LP1_k16
    vmovupd %ymm4, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    vmovupd %ymm6, 64(%rdx)
    vmovupd %ymm7, 96(%rdx)
    addq    $128, %rdx
    addq    $128, %rsi
    subq    $16, %rcx
    jmp     .LP1_b16

.LP1_b4:
    cmpq    $4, %rcx
    jl      .LP1_b1
    vxorpd  %xmm4, %xmm4, %xmm4
    movq    %r14, %r9
    movq    %r15, %rdi
    movq    %rsi, %r8
.LP1_k4:
    vbroadcastsd (%rdi), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  (%r8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $8, %rdi
    leaq    (%r8,%r13,8), %r8
    decq    %r9
    jnz     .LP1_k4
    vmovupd %ymm4, (%rdx)
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .LP1_b4

.LP1_b1:
    testq   %rcx, %rcx
    jle     .LP1_inext
.LP1_b1_loop:
    vxorpd  %xmm4, %xmm4, %xmm4
    movq    %r14, %r9
    movq    %r15, %rdi
    movq    %rsi, %r8
.LP1_k1:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmulsd  (%r8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    addq    $8, %rdi
    leaq    (%r8,%r13,8), %r8
    decq    %r9
    jnz     .LP1_k1
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .LP1_b1_loop

.LP1_inext:
    leaq    (%r15,%r14,8), %r15      /* A   += nk */
    leaq    (%rbp,%r13,8), %rbp      /* tmp += nj */
    decq    %r12
    jnz     .LP1_i

/* ---------------------------------------------------------------- */
/* Phase 2:  D = tmp * C + beta * D                                  */
/* ---------------------------------------------------------------- */
    movq    0(%rsp),  %r12           /* ni        */
    movq    8(%rsp),  %r14           /* nl        */
    movq    16(%rsp), %rbx           /* C base    */
    movq    24(%rsp), %rbp           /* D row     */
    movq    32(%rsp), %r15           /* tmp row   */
    /* %r13 still holds nj (reduction length) */

.LP2_i:
    movq    %r14, %rcx               /* remaining columns (l) */
    movq    %rbp, %rdx               /* dst in D row          */
    movq    %rbx, %rsi               /* C column-block base   */

.LP2_b16:
    cmpq    $16, %rcx
    jl      .LP2_b4
    vmovupd (%rdx), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmovupd 64(%rdx), %ymm6
    vmovupd 96(%rdx), %ymm7
    vmulpd  %ymm1, %ymm4, %ymm4      /* beta*D */
    vmulpd  %ymm1, %ymm5, %ymm5
    vmulpd  %ymm1, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm7, %ymm7
    movq    %r13, %r9                /* j counter */
    movq    %r15, %rdi               /* &tmp[i][0] */
    movq    %rsi, %r8                /* &C[0][l0]  */
.LP2_k16:
    vbroadcastsd (%rdi), %ymm3
    vmovupd (%r8), %ymm8
    vmovupd 32(%r8), %ymm9
    vmovupd 64(%r8), %ymm10
    vmovupd 96(%r8), %ymm11
    vmulpd  %ymm3, %ymm8, %ymm8
    vmulpd  %ymm3, %ymm9, %ymm9
    vmulpd  %ymm3, %ymm10, %ymm10
    vmulpd  %ymm3, %ymm11, %ymm11
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm11, %ymm7, %ymm7
    addq    $8, %rdi
    leaq    (%r8,%r14,8), %r8        /* next C row */
    decq    %r9
    jnz     .LP2_k16
    vmovupd %ymm4, (%rdx)
    vmovupd %ymm5, 32(%rdx)
    vmovupd %ymm6, 64(%rdx)
    vmovupd %ymm7, 96(%rdx)
    addq    $128, %rdx
    addq    $128, %rsi
    subq    $16, %rcx
    jmp     .LP2_b16

.LP2_b4:
    cmpq    $4, %rcx
    jl      .LP2_b1
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    movq    %r13, %r9
    movq    %r15, %rdi
    movq    %rsi, %r8
.LP2_k4:
    vbroadcastsd (%rdi), %ymm3
    vmulpd  (%r8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $8, %rdi
    leaq    (%r8,%r14,8), %r8
    decq    %r9
    jnz     .LP2_k4
    vmovupd %ymm4, (%rdx)
    addq    $32, %rdx
    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .LP2_b4

.LP2_b1:
    testq   %rcx, %rcx
    jle     .LP2_inext
.LP2_b1_loop:
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    movq    %r13, %r9
    movq    %r15, %rdi
    movq    %rsi, %r8
.LP2_k1:
    vmovsd  (%rdi), %xmm3
    vmulsd  (%r8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    addq    $8, %rdi
    leaq    (%r8,%r14,8), %r8
    decq    %r9
    jnz     .LP2_k1
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rcx
    jnz     .LP2_b1_loop

.LP2_inext:
    leaq    (%rbp,%r14,8), %rbp      /* D   += nl */
    leaq    (%r15,%r13,8), %r15      /* tmp += nj */
    decq    %r12
    jnz     .LP2_i

.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
