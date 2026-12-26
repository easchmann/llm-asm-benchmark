# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular, row-major).
# L is n x n row-major; entries with j > i are ignored (already handled,
# since we only ever multiply x[j] against L values for j <= i).
#
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
# Uses only AVX (VEX-encoded SSE + 256-bit), no AVX-512.

    .text
    .globl  trmv
    .p2align 4
trmv:
    mov     r8, rdi                 /* r8 = rows remaining (counts down from n) */
    vxorpd  ymm4, ymm4, ymm4       /* secondary accumulator, zeroed            */

.Lrow_loop:
    /* Number of valid elements in this row: k = i + 1 = n - r8 + 1 */
    mov     rax, rdi
    sub     rax, r8
    inc     rax                     /* rax = k */

    mov     r9, rsi                 /* r9 = moving pointer into L row           */
    mov     r10, rdx                /* r10 = moving pointer into x              */
    mov     r11, rax
    shr     r11, 2                  /* r11 = number of full 4-element blocks    */

    vxorpd  ymm0, ymm0, ymm0        /* primary accumulator                      */
    test    r11, r11
    jz      .Lhsum

    /* Main vector loop: process two 4-element blocks per iteration */
.Lvec_pair:
    cmp     r11, 2
    jb      .Lvec_single
    vmovupd ymm1, [r10]             /* x[j..j+3]      */
    vmulpd  ymm1, ymm1, [r9]        /* * L[i][j..j+3] */
    vmovupd ymm2, [r10 + 32]        /* x[j+4..j+7]    */
    vaddpd  ymm0, ymm0, ymm1
    vmulpd  ymm2, ymm2, [r9 + 32]   /* * L[i][j+4..j+7] */
    vaddpd  ymm4, ymm4, ymm2
    add     r9, 64
    add     r10, 64
    sub     r11, 2
    jnz     .Lvec_pair
    /* fall through to .Lhsum when r11 == 0 */

    /* One leftover 4-element block */
.Lvec_single:
    vmovupd ymm1, [r10]
    vmulpd  ymm1, ymm1, [r9]
    vaddpd  ymm0, ymm0, ymm1
    add     r9, 32
    add     r10, 32
    dec     r11
    jnz     .Lvec_single

.Lhsum:
    /* Combine the two accumulators and do a horizontal sum */
    vaddpd  ymm0, ymm0, ymm4
    vxorpd  ymm4, ymm4, ymm4        /* reset secondary accumulator for next row */
    vextractf128 xmm1, ymm0, 1
    vaddpd  xmm0, xmm0, xmm1        /* {a0+a2, a1+a3} */
    vpermilpd xmm1, xmm0, 1
    vaddsd  xmm0, xmm0, xmm1        /* full horizontal sum in xmm0 low lane */

    /* Scalar tail: remaining (k & 3) elements */
    mov     r11, rax
    and     r11, 3
    jz      .Lstore
.Lscalar_tail:
    vmovsd  xmm2, [r10]             /* x[j]        */
    vmulsd  xmm2, xmm2, [r9]        /* * L[i][j]   */
    vaddsd  xmm0, xmm0, xmm2
    add     r9, 8
    add     r10, 8
    dec     r11
    jnz     .Lscalar_tail

.Lstore:
    vmovsd  [rcx], xmm0             /* y[i] = result */
    add     rcx, 8
    lea     rsi, [rsi + rdi*8]      /* advance to next row of L (row stride n) */
    dec     r8
    jnz     .Lrow_loop
    ret

    .size   trmv, . - trmv
