/* call-id: 257695 */

/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x, rdx = y, result returned in xmm0
 *
 * AVX implementation:
 *   - main loop: 8 doubles per iteration (two 256-bit blocks),
 *     two independent vector accumulators
 *   - second loop: 4 doubles per iteration (one 256-bit block)
 *   - scalar tail for the remaining n % 4 elements
 *   - every instruction is VEX (AVX) encoded to avoid SSE/AVX
 *     transition penalties; vzeroupper before returning
 */

        .text
        .globl  dot
        .type   dot, @function

dot:
        /* scalar accumulator = 0.0 */
        vpxor   %xmm0, %xmm0, %xmm0

        /* vector accumulators = 0.0 */
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm4, %ymm4, %ymm4

        /* ---- main loop: 8 doubles per iteration ---- */
.Lloop8:
        cmp     $8, %rdi
        jb      .Lloop4

        vmovupd   (%rsi), %ymm2
        vmulpd    (%rdx), %ymm2, %ymm2      /* ymm2 = x[i..i+3] * y[i..i+3] */
        vaddpd    %ymm2, %ymm1, %ymm1       /* acc0 += ymm2 */

        vmovupd   32(%rsi), %ymm2
        vmulpd    32(%rdx), %ymm2, %ymm2
        vaddpd    %ymm2, %ymm4, %ymm4       /* acc1 += ymm2 */

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        jmp     .Lloop8

        /* ---- second loop: 4 doubles per iteration ---- */
.Lloop4:
        cmp     $4, %rdi
        jb      .Ltail

        vmovupd (%rsi), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        jmp     .Lloop4

        /* ---- scalar tail: remaining n % 4 elements ---- */
.Ltail:
        test    %rdi, %rdi
        jz      .Lreduce
.Ltail_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2        /* xmm2 = x[i] * y[i] */
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltail_loop

        /* ---- horizontal reduction of the vector accumulators ---- */
.Lreduce:
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1         /* xmm1[0] = sum(acc0) */

        vextractf128 $1, %ymm4, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4         /* xmm4[0] = sum(acc1) */

        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
