/*  double dot(long n, const double *x, const double *y)
 *
 *  System V AMD64 ABI:
 *      rdi = n (number of elements, >= 1)
 *      rsi = x (pointer to n doubles)
 *      rdx = y (pointer to n doubles)
 *      returns the dot product in xmm0
 *
 *  Strategy:
 *      - Main loop: 16 elements per iteration (4 x 256-bit loads each from x
 *        and y) accumulated into 4 independent ymm accumulators.  The
 *        independent accumulators break the loop-carried FP dependency chain.
 *      - The remaining n % 16 elements are folded in with a scalar loop into a
 *        separate accumulator.
 *      - Finally the accumulators are reduced horizontally and returned.
 *
 *  Only AVX instructions (usable on any AVX2-capable CPU) are used, plus a
 *  `vzeroupper' to avoid SSE/AVX transition penalties in the caller.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 5
dot:
        test    %rdi, %rdi
        jle     .Lzero

        /* zero the four vector accumulators and the scalar-tail accumulator */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm15, %ymm15, %ymm15

        mov     %rdi, %rcx
        shr     $4, %rcx              /* rcx = n / 16  (16-element blocks) */
        jz      .Ltail

        .p2align 4
.Lloop16:
        vmovupd (%rsi), %ymm4         /* x[i .. i+3]   */
        vmovupd 32(%rsi), %ymm5       /* x[i+4 .. i+7] */
        vmovupd 64(%rsi), %ymm6       /* x[i+8 .. i+11]*/
        vmovupd 96(%rsi), %ymm7       /* x[i+12 .. 15] */

        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm5, %ymm5
        vmulpd  64(%rdx), %ymm6, %ymm6
        vmulpd  96(%rdx), %ymm7, %ymm7

        vaddpd  %ymm0, %ymm4, %ymm0
        vaddpd  %ymm1, %ymm5, %ymm1
        vaddpd  %ymm2, %ymm6, %ymm2
        vaddpd  %ymm3, %ymm7, %ymm3

        add     $128, %rsi
        add     $128, %rdx
        dec     %rcx
        jnz     .Lloop16

        and     $15, %rdi             /* rdi = remaining element count */

        .p2align 4
.Ltail:
        test    %rdi, %rdi
        jz      .Lreduce

.Lloop1:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm15, %xmm4, %xmm15
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Lloop1

.Lreduce:
        vaddpd  %ymm0, %ymm2, %ymm0
        vaddpd  %ymm1, %ymm3, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm0      /* 16 partial sums reduced to 4 */
        vaddpd  %ymm0, %ymm15, %ymm0     /* unused lanes of ymm15 are 0 */

        vextractf128 $1, %ymm0, %xmm1    /* high half */
        vaddpd  %xmm0, %xmm1, %xmm0      /* 4 -> 2 */
        vunpckhpd %xmm0, %xmm0, %xmm1    /* upper double lane */
        vaddsd  %xmm0, %xmm1, %xmm0      /* final sum in xmm0 */

        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
