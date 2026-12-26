/*
 *  dot.S  --  double dot(long n, const double *x, const double *y)
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *  Uses only SSE2/AVX/AVX2 (VEX-encoded) instructions -- no AVX-512, no calls.
 *
 *  Main loop: 16 doubles (4 ymm-wide chunks, 4 independent accumulators)
 *  per iteration for ILP; the remaining 0..15 elements are handled with
 *  8/4/2/1-element steps.  All loads are VMOVPD (unaligned), so no
 *  particular alignment of x or y is assumed.
 */

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        /* rdi = n, rsi = x, rdx = y   ->   result in xmm0 */

        movq    %rdi, %rcx              /* rcx = remaining element count  */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator 0           */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator 1           */
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator 2           */
        vxorpd  %ymm3, %ymm3, %ymm3     /* vector accumulator 3           */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar tail accumulator        */

        cmpq    $16, %rcx
        jb      .Lfold

        .align  16
.Lloop16:
        vmovupd 0(%rsi), %ymm4          /* x[i .. i+3]                    */
        vmovupd 0(%rdx), %ymm5          /* y[i .. i+3]                    */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4         /* x[i+4 .. i+7]                  */
        vmovupd 32(%rdx), %ymm5         /* y[i+4 .. i+7]                  */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4         /* x[i+8 .. i+11]                 */
        vmovupd 64(%rdx), %ymm5         /* y[i+8 .. i+11]                 */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm4         /* x[i+12 .. i+15]                */
        vmovupd 96(%rdx), %ymm5         /* y[i+12 .. i+15]                */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lloop16

.Lfold:
        /* fold the four vector accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* ---- tail: 8 elements ---- */
        cmpq    $8, %rcx
        jb      .Ltail4
        vmovupd 0(%rsi), %ymm4
        vmovupd 0(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx

.Ltail4:
        /* ---- tail: 4 elements ---- */
        cmpq    $4, %rcx
        jb      .Ltail2
        vmovupd 0(%rsi), %ymm4
        vmovupd 0(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx

.Ltail2:
        /* ---- tail: 2 elements (scalar, into the scalar accumulator) ---- */
        cmpq    $2, %rcx
        jb      .Ltail1
        vmovsd  0(%rsi), %xmm4
        vmulsd  0(%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        vmovsd  8(%rsi), %xmm4
        vmulsd  8(%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rcx

.Ltail1:
        /* ---- tail: 1 element ---- */
        testq   %rcx, %rcx
        je      .Lreduce
        vmovsd  0(%rsi), %xmm4
        vmulsd  0(%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7

.Lreduce:
        /* horizontal sum of the 4 lanes of ymm0 */
        vextractf128 $1, %ymm0, %xmm4   /* xmm4 = upper 128 bits          */
        vaddpd  %xmm4, %xmm0, %xmm0     /* [a0+a2, a1+a3]                 */
        vshufpd $1, %xmm0, %xmm0, %xmm4 /* swap the two partial sums      */
        vaddsd  %xmm4, %xmm0, %xmm0     /* full vector sum in element 0   */
        vaddsd  %xmm7, %xmm0, %xmm0     /* + scalar tail contribution     */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
