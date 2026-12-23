/*
 * dot.s -- dot product of two double-precision vectors
 *
 *   double dot(long n, const double *x, const double *y);
 *
 * x86-64, GNU assembler (AT&T syntax), System V AMD64 ABI:
 *
 *   rdi = n          (long, n >= 1)
 *   rsi = x          (const double *)
 *   rdx = y          (const double *)
 *   return value     in xmm0 (double)
 *
 * Strategy
 * --------
 *  - main loop: 16 doubles per iteration with four 256-bit AVX accumulators
 *    (four parallel dependency chains, so the 8-cycle latency of
 *     mul + add is hidden behind the other chains)
 *  - tail:      up to 3 blocks of 4 doubles with AVX, then up to 3
 *    scalar elements with SSE2-style scalar ops kept in their own
 *    accumulator (vector-total + scalar total are merged at the end)
 *  - final:     pairwise (tree) reduction of the 4 x 4 lanes => no single
 *    long dependency chain at the end, and better numerical behaviour than
 *    a purely sequential accumulation.
 *
 * Only SSE2/AVX/AVX2-class instructions are used (in fact no AVX2-only
 * instruction is needed, only AVX); no AVX-512, no calls to other code.
 * All loads use unaligned forms so arbitrary alignment is safe.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        .cfi_startproc

        /* ---- zero the accumulators ------------------------------- */
        /* ymm0..ymm3 : 16-lane vector accumulators                   */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        /* xmm8      : scalar tail accumulator (only lane 0 is used) */
        vxorpd  %ymm8, %ymm8, %ymm8

        /* ---- main loop: 16 elements (2 * 128 bytes) per pass ------ */
        mov     %rdi, %rcx
        shr     $4, %rcx                /* rcx = n / 16 */
        je      .Lmain_done

        .p2align 4
.Lloop16:
        vmovupd   0(%rsi), %ymm4
        vmovupd  32(%rsi), %ymm5
        vmovupd  64(%rsi), %ymm6
        vmovupd  96(%rsi), %ymm7

        vmovupd   0(%rdx), %ymm9
        vmovupd  32(%rdx), %ymm10
        vmovupd  64(%rdx), %ymm11
        vmovupd  96(%rdx), %ymm12

        vmulpd    %ymm9,  %ymm4, %ymm4
        vmulpd   %ymm10,  %ymm5, %ymm5
        vmulpd   %ymm11,  %ymm6, %ymm6
        vmulpd   %ymm12,  %ymm7, %ymm7

        vaddpd    %ymm4, %ymm0, %ymm0
        vaddpd    %ymm5, %ymm1, %ymm1
        vaddpd    %ymm6, %ymm2, %ymm2
        vaddpd    %ymm7, %ymm3, %ymm3

        add     $128, %rsi
        add     $128, %rdx
        dec     %rcx
        jnz     .Lloop16

.Lmain_done:
        /* ---- tail: n & 15 remaining elements ---------------------- */
        mov     %rdi, %rcx
        and     $15, %rcx               /* rcx = n mod 16, 0..15 */
        mov     %rcx, %rax
        shr     $2, %rax                /* rax = number of 4-element blocks */
        je      .Ltail1

        .p2align 4
.Lloop4:
        vmovupd   (%rsi), %ymm4
        vmovupd   (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $32, %rsi
        add     $32, %rdx
        dec     %rax
        jnz     .Lloop4

.Ltail1:
        and     $3, %rcx                /* remaining singles, 0..3 */
        jz      .Lreduce

        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8     /* scalar accumulator (lane 0) */
        add     $8, %rsi
        add     $8, %rdx
        dec     %rcx
        jnz     .Lloop1

        /* ---- reduction ------------------------------------------- */
.Lreduce:
        /* pairwise merge of the four vector accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* sum the 4 lanes of ymm0 */
        vextractf128 $1, %ymm0, %xmm1   /* high pair */
        vaddpd   %xmm1,  %xmm0, %xmm0   /* [a0+a2, a1+a3] */
        vpermilpd $1,    %xmm0, %xmm1   /* lane1 -> lane0 */
        vaddsd   %xmm1,  %xmm0, %xmm0   /* a0+a2+a1+a3 */

        /* add the scalar tail sum */
        vaddsd   %xmm8,  %xmm0, %xmm0

        vzeroupper
        ret
        .cfi_endproc

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
