/*
 * double nrm2(long n, const double *x);
 *
 * Computes  sqrt( sum_{i=0}^{n-1} x[i]*x[i] )  for a dense array of n doubles.
 *
 * System V AMD64:   n  -> %rdi   (n >= 1)
 *                   x  -> %rsi
 *                   result -> %xmm0
 *
 * Uses AVX 256-bit packed doubles (4 doubles/vector) plus SSE2 scalar ops.
 * No calls, no memory writes, no stack usage, no callee-saved registers.
 *
 * The element count is decomposed purely by its low bits into three disjoint,
 * exhaustive parts that together cover every element exactly once:
 *      n8 = n >>> 3        complete blocks of 8 doubles   (main loop)
 *      n4 = (n >> 2) & 1   one optional block of 4 doubles (middle stage)
 *      n1 = n & 3          0..3 leftover scalars          (tail)
 * so every load lies strictly inside [x, x + 8*n) with no overread.
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* ---- dispatch: build the three counters ------------------------- */
    movq    %rdi, %rcx              /* rcx = n                            */
    shrq    $3, %rcx                /* rcx = n8 = n >>> 3  (main blocks)  */
    movq    %rdi, %r8               /* r8  = n                            */
    andq    $3, %r8                 /* r8  = n1 = n & 3   (tail items)    */

    /* ---- zero the accumulators ------------------------------------- */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accA (4 doubles)                   */
    vxorpd  %ymm2, %ymm2, %ymm2     /* accB (4 doubles)                   */
    vxorpd  %xmm5, %xmm5, %xmm5     /* accS (scalar tail)                 */

    movq    %rsi, %rdx              /* walking pointer rdx = x            */

    /* ---- Stage A: 8 doubles (64 bytes) per iteration ---------------- */
    testq   %rcx, %rcx
    je      .Lmid
    .p2align 4
.Lmain:
    vmovupd (%rdx), %ymm0           /* x[8i .. 8i+3]                      */
    vmulpd  %ymm0, %ymm0, %ymm0     /* square                             */
    vaddpd  %ymm1, %ymm0, %ymm1     /* accA += first half                 */

    vmovupd 32(%rdx), %ymm0         /* x[8i+4 .. 8i+7]                    */
    vmulpd  %ymm0, %ymm0, %ymm0     /* square                             */
    vaddpd  %ymm2, %ymm0, %ymm2     /* accB += second half                */

    addq    $64, %rdx
    decq    %rcx
    jne     .Lmain
    /* rdx = x + 8*(n & ~7) */

.Lmid:
    /* ---- Stage B: one optional block of 4 doubles (32 bytes) -------- */
    testq   $4, %rdi                /* bit 2 of n:  (n & 4) != 0 ?        */
    je      .Lchk
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm1     /* accA += the 4-block                */
    addq    $32, %rdx
    /* rdx = x + 8*(n & ~3) */

.Lchk:
    /* ---- Stage C: scalar tail, n1 = 0..3 elements ------------------ */
    testq   %r8, %r8
    je      .Lreduce
    .p2align 4
.Ltail:
    movsd   (%rdx), %xmm0           /* one leftover double                */
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm5            /* accS += x[i]*x[i]                  */
    addq    $8, %rdx
    decq    %r8
    jne     .Ltail

.Lreduce:
    /* ---- Stage D: horizontal reduction + sqrt ---------------------- */
    /* sA = sum of the four lanes of accA                                */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3     /* xmm3[0] = sA                       */

    /* sB = sum of the four lanes of accB                                */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm2, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4     /* xmm4[0] = sB                       */

    /* s = accS + sA + sB  (fixed order)                                 */
    vaddsd  %xmm3, %xmm5, %xmm0     /* xmm0 = accS + sA                   */
    vaddsd  %xmm4, %xmm0, %xmm0     /* xmm0 = (accS + sA) + sB            */

    vsqrtsd %xmm0, %xmm0, %xmm0     /* return sqrt(s) in %xmm0            */
    vzeroupper
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
