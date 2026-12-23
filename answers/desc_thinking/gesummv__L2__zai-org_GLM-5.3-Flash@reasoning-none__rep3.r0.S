/* ----------------------------------------------------------------------------
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 *   y = alpha * (A * x) + beta * (B * x)
 *
 *   A, B : n x n, row-major  (element (i,j) at index i*n + j)
 *   x    : length n input vector
 *   y    : length n output vector (written previously undefined)
 *   tmp  : length n scratch (not needed by this implementation)
 *
 * System V AMD64 argument registers:
 *   n -> %rdi, alpha -> %xmm0, beta -> %xmm1, A -> %rsi, B -> %rdx,
 *   tmp -> %rcx, x -> %r8, y -> %r9
 *
 * Per row i we compute the two dot products dA = sum_j A[i][j]*x[j] and
 * dB = sum_j B[i][j]*x[j] simultaneously with AVX (8 doubles/iteration,
 * two lanes sets each, plus a scalar tail loop), then store
 *   y[i] = alpha*dA + beta*dB.
 * Only AVX1 (VEX) instructions are used; no AVX-512, no calls.
 * --------------------------------------------------------------------------*/

    .text
    .globl  gesummv
    .type   gesummv, @function
    .p2align 4
gesummv:
    push    %rbx                        /* callee-saved registers         */
    push    %r14

    mov     %rdi,  %r14                 /* r14 = n (row count)            */
    mov     %rdi,  %r11
    and     $-8,   %r11                 /* r11 = n & ~7 (vector limit)    */
    vmovapd %xmm0, %xmm12               /* xmm12 = alpha                  */
    vmovapd %xmm1, %xmm13               /* xmm13 = beta                   */
    xor     %ebx,  %ebx                 /* i = 0 (row index)              */

/* ------------------------- main loop over rows ------------------------- */
.Louter:
    cmp     %r14,  %rbx                 /* i >= n ?  -> done              */
    jae     .Ldone

    vxorpd  %ymm0,  %ymm0,  %ymm0       /* accA0 = 0                      */
    vxorpd  %ymm1,  %ymm1,  %ymm1       /* accA1 = 0                      */
    vxorpd  %ymm7,  %ymm7,  %ymm7       /* accB0 = 0                      */
    vxorpd  %ymm8,  %ymm8,  %ymm8       /* accB1 = 0                      */

    xor     %r10d, %r10d                /* j = 0 (column index in row)    */
    cmp     %r11,  %r10
    jae     .Ltail                      /* n < 8: vector loop is empty    */

/* ---- vector loop: 8 doubles per iteration ----------------------------- */
    .p2align 4
.Lvec:
    vmovupd (%rsi,%r10,8),   %ymm2      /* a0 = A[i][j   .. j+3]          */
    vmovupd 32(%rsi,%r10,8), %ymm4      /* a1 = A[i][j+4 .. j+7]          */
    vmovupd (%rdx,%r10,8),   %ymm3      /* b0 = B[i][j   .. j+3]          */
    vmovupd 32(%rdx,%r10,8), %ymm9      /* b1 = B[i][j+4 .. j+7]          */
    vmovupd (%r8, %r10,8),   %ymm6      /* x0 = x[j   .. j+3]             */
    vmovupd 32(%r8, %r10,8), %ymm10     /* x1 = x[j+4 .. j+7]             */

    vmulpd  %ymm6,  %ymm2,  %ymm2       /* a0 *= x0                       */
    vmulpd  %ymm6,  %ymm3,  %ymm3       /* b0 *= x0                       */
    vmulpd  %ymm10, %ymm4,  %ymm4       /* a1 *= x1                       */
    vmulpd  %ymm10, %ymm9,  %ymm9       /* b1 *= x1                       */

    vaddpd  %ymm2,  %ymm0,  %ymm0       /* accA0 += a0                    */
    vaddpd  %ymm4,  %ymm1,  %ymm1       /* accA1 += a1                    */
    vaddpd  %ymm3,  %ymm7,  %ymm7       /* accB0 += b0                    */
    vaddpd  %ymm9,  %ymm8,  %ymm8       /* accB1 += b1                    */

    add     $8,    %r10
    cmp     %r11,  %r10
    jb      .Lvec

/* ---- scalar remainder: up to 7 leftover elements ----------------------- */
.Ltail:
    vxorpd  %xmm4,  %xmm4,  %xmm4       /* remA = 0 (tail of A row)       */
    vxorpd  %xmm5,  %xmm5,  %xmm5       /* remB = 0 (tail of B row)       */
    cmp     %r14,  %r10
    jae     .Lhsum                      /* n was a multiple of 8          */
    .p2align 4
.LtailLoop:
    vmovsd  (%rsi,%r10,8),   %xmm2
    vmovsd  (%rdx,%r10,8),   %xmm3
    vmovsd  (%r8, %r10,8),   %xmm6
    vmulsd  %xmm6,  %xmm2,  %xmm2       /* A[i][j] * x[j]                 */
    vmulsd  %xmm6,  %xmm3,  %xmm3       /* B[i][j] * x[j]                 */
    vaddsd  %xmm2,  %xmm4,  %xmm4       /* remA += ...                    */
    vaddsd  %xmm3,  %xmm5,  %xmm5       /* remB += ...                    */
    inc     %r10
    cmp     %r14,  %r10
    jb      .LtailLoop

/* ---- horizontal reductions -------------------------------------------- */
.Lhsum:
    /* dA = hsum(accA0) + hsum(accA1) + remA */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2,  %xmm0,  %xmm0
    vhaddpd %xmm0,  %xmm0,  %xmm0       /* low lane = sum of accA0 lanes  */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2,  %xmm1,  %xmm1
    vhaddpd %xmm1,  %xmm1,  %xmm1       /* low lane = sum of accA1 lanes  */
    vaddsd  %xmm1,  %xmm0,  %xmm0       /* dA (vector part)               */
    vaddsd  %xmm4,  %xmm0,  %xmm0       /* dA += remainder                */

    /* dB = hsum(accB0) + hsum(accB1) + remB */
    vextractf128 $1, %ymm7, %xmm2
    vaddpd  %xmm2,  %xmm7,  %xmm7
    vhaddpd %xmm7,  %xmm7,  %xmm7
    vextractf128 $1, %ymm8, %xmm2
    vaddpd  %xmm2,  %xmm8,  %xmm8
    vhaddpd %xmm8,  %xmm8,  %xmm8
    vaddsd  %xmm8,  %xmm7,  %xmm1       /* dB (vector part)               */
    vaddsd  %xmm5,  %xmm1,  %xmm1       /* dB += remainder                */

    /* y[i] = alpha * dA + beta * dB */
    vmulsd  %xmm12, %xmm0,  %xmm0
    vmulsd  %xmm13, %xmm1,  %xmm1
    vaddsd  %xmm1,  %xmm0,  %xmm0
    vmovsd  %xmm0,  (%r9)
    add     $8,    %r9

    /* advance to the next A/B rows (each row is n doubles) */
    lea     (%rsi,%r14,8), %rsi
    lea     (%rdx,%r14,8), %rdx
    inc     %rbx
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r14
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
