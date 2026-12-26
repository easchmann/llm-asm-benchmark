/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 *   x1[i] += sum_j A[i*n+j] * y_1[j]        (i = 0 .. n-1)
 *   x2[j] += sum_i A[i*n+j] * y_2[i]        (j = 0 .. n-1)
 *
 * A is stored row-major, n x n.
 *
 * Register usage (System V):
 *   rdi = n                     (never modified)
 *   rsi = x1 pointer            (advances 8 bytes per row)
 *   rbx = y_1 base pointer
 *   r12 = x2 base pointer
 *   r13 = y_2 pointer           (advances 8 bytes per row)
 *   r9  = A row pointer         (advances 8*n bytes per row)
 *   r14 = 8*n  (row stride)
 *   r15 = row counter
 *   r8, r10, r11, rdx, rcx = scratch inside the loops
 *
 * SSE2 / AVX / AVX2 only (no AVX-512), no calls out.
 */

    .text
    .p2align 4
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* rows remaining     */
    movq    %rdi, %r14
    shlq    $3,   %r14              /* r14 = 8*n          */
    movq    %rcx, %rbx              /* rbx = y_1          */
    movq    %rdx, %r12              /* r12 = x2           */
    movq    %r8,  %r13              /* r13 = y_2 (walk)   */
    /* r9  = A   (walk) */
    /* rsi = x1  (walk) */

/* ------------------------------------------------------------------ *
 *  for (i = 0; i < n; ++i)                                            *
 * ------------------------------------------------------------------ */
.Lrow:

/* ================================================================ *
 *  x1[i] += dot(A[i,*], y_1)                                        *
 * ================================================================ */
    movq    %r9,  %r11              /* A  walk pointer                */
    movq    %rbx, %rcx              /* y1 walk pointer                */

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4     /* 4-wide tail accumulator        */
    vxorpd  %ymm8, %ymm8, %ymm8     /* 2/1-wide tail accumulator      */

    movq    %rdi, %r8
    shrq    $4,   %r8               /* n >> 4 chunks of 16 elements   */
    jz      .Ldot16_done

    .p2align 4
.Ldot16:
    vmovupd   (%r11),      %ymm5
    vmovupd  32(%r11),     %ymm6
    vmovupd  64(%r11),     %ymm7
    vmovupd  96(%r11),     %ymm9

    vmulpd   (%rcx),       %ymm5, %ymm5
    vmulpd  32(%rcx),      %ymm6, %ymm6
    vmulpd  64(%rcx),      %ymm7, %ymm7
    vmulpd  96(%rcx),      %ymm9, %ymm9

    vaddpd   %ymm5, %ymm0, %ymm0
    vaddpd   %ymm6, %ymm1, %ymm1
    vaddpd   %ymm7, %ymm2, %ymm2
    vaddpd   %ymm9, %ymm3, %ymm3

    addq    $128, %r11
    addq    $128, %rcx
    decq    %r8
    jnz     .Ldot16

.Ldot16_done:
    movq    %rdi, %r8
    andq    $15,  %r8
    shrq    $2,   %r8               /* remaining 4-element chunks     */
    jz      .Ldot_tail

    .p2align 4
.Ldot4:
    vmovupd   (%r11), %ymm5
    vmulpd   (%rcx), %ymm5, %ymm5
    vaddpd   %ymm5,  %ymm4, %ymm4
    addq    $32,  %r11
    addq    $32,  %rcx
    decq    %r8
    jnz     .Ldot4

.Ldot_tail:                          /* leftovers: n & 3 elements      */
    testq   $2,   %rdi
    jz      .Ldot_tail1
    vmovupd   (%r11), %xmm5
    vmulpd   (%rcx), %xmm5, %xmm5
    vaddpd   %xmm5,  %xmm8, %xmm8    /* lanes 0,1; lanes 2,3 = 0     */
    addq    $16,  %r11
    addq    $16,  %rcx

.Ldot_tail1:
    testq   $1,   %rdi
    jz      .Ldot_sum
    vmovsd    (%r11), %xmm5
    vmulsd   (%rcx), %xmm5, %xmm5
    vaddsd   %xmm5,  %xmm8, %xmm8    /* lane 0 (+ lane1 preserved)   */

.Ldot_sum:
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm8, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm1, %xmm5
    vextractf128 $1, %ymm2, %xmm6
    vextractf128 $1, %ymm3, %xmm7

    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3

    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0      /* xmm0[0] = full dot product   */

    vaddsd  (%rsi), %xmm0, %xmm0     /* + x1[i]                      */
    vmovsd  %xmm0, (%rsi)

/* ================================================================ *
 *  x2[*] += A[i,*] * y_2[i]                                         *
 * ================================================================ */
    vbroadcastsd (%r13), %ymm15      /* broadcast y_2[i]             */
    movq    %r9,  %r11               /* A  walk                      */
    movq    %r12, %rdx               /* x2 walk                      */

    movq    %rdi, %r8
    shrq    $3,   %r8                /* n >> 3 chunks of 8 elements  */
    jz      .Lx2_tail

    .p2align 4
.Lx2_8:
    vmovupd   (%r11),   %ymm0
    vmovupd  32(%r11),  %ymm1

    vmulpd   %ymm15, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm1, %ymm1

    vaddpd   (%rdx),   %ymm0, %ymm0
    vaddpd  32(%rdx),  %ymm1, %ymm1

    vmovupd  %ymm0,   (%rdx)
    vmovupd  %ymm1, 32(%rdx)

    addq    $64,  %r11
    addq    $64,  %rdx
    decq    %r8
    jnz     .Lx2_8

.Lx2_tail:
    testq   $4,   %rdi
    jz      .Lx2_t2
    vmovupd   (%r11), %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0
    vaddpd   (%rdx), %ymm0, %ymm0
    vmovupd  %ymm0, (%rdx)
    addq    $32,  %r11
    addq    $32,  %rdx

.Lx2_t2:
    testq   $2,   %rdi
    jz      .Lx2_t1
    vmovupd   (%r11), %xmm0
    vmulpd   %xmm15, %xmm0, %xmm0
    vaddpd   (%rdx), %xmm0, %xmm0
    vmovupd  %xmm0, (%rdx)
    addq    $16,  %r11
    addq    $16,  %rdx

.Lx2_t1:
    testq   $1,   %rdi
    jz      .Lrow_next
    vmovsd   (%r11), %xmm0
    vmulsd   %xmm15, %xmm0, %xmm0
    vaddsd   (%rdx), %xmm0, %xmm0
    vmovsd   %xmm0, (%rdx)

/* ------------------------------------------------------------------ *
 *  next row                                                           *
 * ------------------------------------------------------------------ */
.Lrow_next:
    addq    %r14, %r9                /* next row of A                */
    addq    $8,   %rsi               /* next x1 element              */
    addq    $8,   %r13               /* next y_2 element             */
    decq    %r15
    jnz     .Lrow

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
