# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular, row-major).
# L is n x n row-major; entries with j > i are never read.
#
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
# Uses AVX (128/256-bit), no AVX-512, no external calls.

    .text
    .globl  trmv
    .p2align 4
trmv:
    movq    %rdi, %r8               /* r8 = rows remaining (counts down from n) */
    vxorpd  %ymm4, %ymm4, %ymm4     /* secondary accumulator, zeroed            */

.Lrow_loop:
    /* Number of valid elements in this row: k = i + 1 = n - r8 + 1 */
    movq    %rdi, %rax
    subq    %r8, %rax
    incq    %rax                    /* rax = k */

    movq    %rsi, %r9               /* r9 = moving pointer into L row           */
    movq    %rdx, %r10              /* r10 = moving pointer into x              */
    movq    %rax, %r11
    shrq    $2, %r11                /* r11 = number of full 4-element blocks    */

    vxorpd  %ymm0, %ymm0, %ymm0     /* primary accumulator                      */
    testq   %r11, %r11
    jz      .Lhsum

    /* Main vector loop: process two 4-element blocks per iteration */
.Lvec_pair:
    cmpq    $2, %r11
    jb      .Lvec_single
    vmovupd (%r10), %ymm1           /* x[j..j+3]        */
    vmulpd  (%r9), %ymm1, %ymm1     /* * L[i][j..j+3]   */
    vmovupd 32(%r10), %ymm2         /* x[j+4..j+7]      */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  32(%r9), %ymm2, %ymm2   /* * L[i][j+4..j+7] */
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $64, %r9
    addq    $64, %r10
    subq    $2, %r11
    jnz     .Lvec_pair
    jmp     .Lhsum                  /* r11 == 0: done with full blocks */

    /* One leftover 4-element block */
.Lvec_single:
    vmovupd (%r10), %ymm1
    vmulpd  (%r9), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r9
    addq    $32, %r10
    decq    %r11
    jnz     .Lvec_single

.Lhsum:
    /* Combine the two accumulators and do a horizontal sum */
    vaddpd  %ymm4, %ymm0, %ymm0
    vxorpd  %ymm4, %ymm4, %ymm4     /* reset secondary accumulator for next row */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* {a0+a2, a1+a3} */
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     /* full horizontal sum in xmm0 low lane */

    /* Scalar tail: remaining (k & 3) elements */
    movq    %rax, %r11
    andq    $3, %r11
    jz      .Lstore
.Lscalar_tail:
    vmovsd  (%r10), %xmm2           /* x[j]        */
    vmulsd  (%r9), %xmm2, %xmm2     /* * L[i][j]   */
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx)           /* y[i] = result */
    addq    $8, %rcx
    leaq    (%rsi,%rdi,8), %rsi     /* advance to next row of L (row stride n) */
    decq    %r8
    jnz     .Lrow_loop
    ret

    .size   trmv, . - trmv
