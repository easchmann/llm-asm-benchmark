/*
 * double nrm2(long n, const double *x);
 *
 * Computes sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2).
 *
 * Strategy: four independent 256-bit accumulators (16 doubles per main
 * loop iteration) to hide vaddpd latency, tail handling of 8 doubles
 * with TWO ymm loads (both halves!), 4 doubles with one ymm load, and
 * the remaining 0..3 elements scalar; then a horizontal reduction and
 * a final vsqrtsd.
 *
 * GNU as, AT&T syntax, x86-64 System V ABI. Uses SSE2/AVX only.
 */

        .text
        .p2align 4
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* %rdi = n, %rsi = x */

        /* Zero the four vector accumulators (4 lane-sums each). */
        vpxor   %xmm0, %xmm0, %xmm0
        vpxor   %xmm1, %xmm1, %xmm1
        vpxor   %xmm2, %xmm2, %xmm2
        vpxor   %xmm3, %xmm3, %xmm3

        /*
         * Main loop: 16 doubles per iteration.
         * Squares loaded elements and accumulates into 4
         * independent accumulators.
         */
.Lloop16:
        cmp     $16, %rdi
        jb      .Ltail8
        vmovupd    0(%rsi), %ymm4
        vmovupd   32(%rsi), %ymm5
        vmovupd   64(%rsi), %ymm6
        vmovupd   96(%rsi), %ymm7
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $128, %rsi
        sub     $16, %rdi
        jnz     .Lloop16

        /* 8 doubles left?  Must load BOTH 4-double halves. */
.Ltail8:
        cmp     $8, %rdi
        jb      .Ltail4
        vmovupd    0(%rsi), %ymm4
        vmovupd  32(%rsi), %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $64, %rsi
        sub     $8, %rdi

        /* 4 doubles left? */
.Ltail4:
        cmp     $4, %rdi
        jb      .Lscalar
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        add     $32, %rsi
        sub     $4, %rdi

        /* Remaining 0..3 doubles, one at a time.  Accumulate into
           %xmm6 (upper lanes are zeroed here; ymm6 is dead by now). */
.Lscalar:
        vpxor   %xmm6, %xmm6, %xmm6
        test    %rdi, %rdi
        jz      .Lreduce
.Lscalar_loop:
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        add     $8, %rsi
        dec     %rdi
        jnz     .Lscalar_loop

        /* Horizontal reduction of the four lane sums plus scalar tail. */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm0, %ymm0
        /* high 128 bits -> xmm1 */
        vextractf128 $1, %ymm0, %xmm1
        /* now xmm0 = [a, b] where a = low-lane total, b = high-lane total */
        vaddpd  %xmm1, %xmm0, %xmm0
        /* swap halves: xmm1 = [b, a] */
        vpermilpd $1, %xmm0, %xmm1
        /* low element = a + b */
        vaddsd  %xmm1, %xmm0, %xmm0
        /* result = sqrt(sum of squares) */
        vsqrtsd %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
