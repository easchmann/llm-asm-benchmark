/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  rdi = n, rsi = x, rdx = y   ->  result in xmm0
 *
 * Vectorized with AVX2 (2 x 32-byte loads per inner iteration),
 * scalar remainder handling, horizontal reduction at the end.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        cmpq    $8, %rdi                # fewer than 8 elements?
        jb      .Lsmall                 # -> plain scalar loop

        /* ---- vector phase: process n / 8 blocks of 8 doubles ---- */
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A (4 doubles)
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator B (4 doubles)
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar accumulator for the tail

        movq    %rdi, %rcx
        shrq    $3, %rcx                # rcx = n / 8

        .p2align 4
.Lblock:
        vmovupd (%rsi), %ymm2           # x[i .. i+3]
        vmovupd 32(%rsi), %ymm3         # x[i+4 .. i+7]
        vmulpd  (%rdx), %ymm2, %ymm2    # * y[i .. i+3]
        vmulpd  32(%rdx), %ymm3, %ymm3  # * y[i+4 .. i+7]
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lblock

        /* ---- scalar tail: n % 8 remaining elements ---- */
        movq    %rdi, %rcx
        andq    $7, %rcx
        jz      .Lreduce
        .p2align 4
.Ltail:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail

        /* ---- horizontal reduction of the two vector accumulators ---- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm2   # high 4 doubles of A
        vaddpd  %xmm2, %xmm0, %xmm0     # 2 partial sums
        vextractf128 $1, %ymm1, %xmm2   # high 4 doubles of B
        vaddpd  %xmm2, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # lane 0 = total of the 8 lanes
        vaddsd  %xmm5, %xmm0, %xmm0     # + tail sum
        vzeroupper
        ret

        /* ---- tiny-n path: n in [1,7] ---- */
        .p2align 4
.Lsmall:
        vxorpd  %xmm0, %xmm0, %xmm0
.Lsloop:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsloop
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
