/*  double nrm2(long n, const double *x)
 *
 *  Computes the Euclidean norm ||x||_2 = sqrt( sum_i x[i]^2 )
 *  for x[0 .. n-1].
 *
 *  System V AMD64 ABI:  n in %rdi, x in %rsi, result in %xmm0.
 *
 *  Algorithm: 8-wide AVX main loop (2 accumulators), then 4/2/1-wide
 *  tails, then a horizontal reduction and one scalar sqrt.  Every load
 *  is unaligned and never reads past x + 8*n.
 *
 *  Instructions used: SSE2 scalar + AVX 256-bit packed (vmulpd/vaddpd),
 *  no FMA, no AVX-512, no external calls.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        /* Defensive: n <= 0 -> return 0.0 */
        testq   %rdi, %rdi
        jle     .Lzero

        /* Zero every accumulator so the tail paths can simply accumulate. */
        vxorpd  %ymm0, %ymm0, %ymm0          /* main accumulator A (4 lanes) */
        vxorpd  %ymm1, %ymm1, %ymm1          /* main accumulator B (4 lanes) */
        vxorpd  %ymm4, %ymm4, %ymm4          /* 4-wide tail accumulator      */
        vxorpd  %xmm5, %xmm5, %xmm5          /* 2-wide tail accumulator      */
        vxorpd  %xmm6, %xmm6, %xmm6          /* scalar tail accumulator      */

        /* nb = n >> 3   in %rcx ;  rem = n & 7  in %r8 ;  ptr in %rdx */
        movq    %rdi, %rcx
        movq    %rdi, %r8
        shrq    $3, %rcx
        andq    $7, %r8
        movq    %rsi, %rdx

        testq   %rcx, %rcx
        jz      .Ltail

        /* ---------- main loop: 8 doubles (64 bytes) per iteration ---------- */
        .p2align 4
.Lloop:
        vmovupd (%rdx), %ymm2                 /* x[0..3]   */
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm3               /* x[4..7]   */
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lloop

        /* ------------------------ remainder (rem = n & 7) ------------------ */
.Ltail:
        /* one 4-wide chunk */
        cmpl    $4, %r8d
        jb      .Ltail2
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $32, %rdx
        subl    $4, %r8d

.Ltail2:
        /* one 2-wide chunk */
        cmpl    $2, %r8d
        jb      .Ltail1
        vmovupd (%rdx), %xmm7
        vmulpd  %xmm7, %xmm7, %xmm7
        vaddpd  %xmm7, %xmm5, %xmm5
        addq    $16, %rdx
        subl    $2, %r8d

.Ltail1:
        /* at most one scalar element */
        testl   %r8d, %r8d
        jz      .Lreduce
        vmovsd  (%rdx), %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6

        /* ---------------- horizontal reduction and sqrt -------------------- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm2
        vextractf128 $1, %ymm1, %xmm3
        vextractf128 $1, %ymm4, %xmm7
        vaddpd  %xmm2, %xmm0, %xmm0
        vaddpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm7, %xmm4, %xmm4
        vaddpd  %xmm1, %xmm0, %xmm0
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm0, %xmm0           /* 2-wide tail accumulator */

        vpermilpd $1, %xmm0, %xmm7            /* swap the two lanes       */
        vaddsd  %xmm7, %xmm0, %xmm0           /* sum of all 8 partials    */
        vaddsd  %xmm6, %xmm0, %xmm0           /* scalar tail accumulator  */

        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
