/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: n  -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * Uses AVX (256-bit, 4 doubles per iteration), unaligned loads,
 * scalar loop for the remaining 0..3 elements.
 */
    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    vpxor   %xmm0, %xmm0, %xmm0     /* zero accumulator (all lanes) */

    /*
     * Main loop: process 4 doubles per iteration.
     * Each of the 4 ymm0 lanes accumulates its own partial sum.
     */
    .p2align 4
.Lloop:
    cmp     $4, %rdi
    jl      .Ltail

    vmovupd (%rsi), %ymm1           /* x[i..i+3] */
    vmovupd (%rdx), %ymm2           /* y[i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1     /* xmm1 = x * y (elementwise) */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate lane-wise */

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lloop

    /*
     * Tail: 0..3 remaining elements, scalar.
     * Tail products are added into lane 0 of ymm0, which is fine
     * since the horizontal reduction below sums all lanes anyway.
     */
.Ltail:
    test    %rdi, %rdi
    jz      .Lreduce
    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

    /*
     * Horizontal reduction of ymm0 = [s0, s1, s2, s3]:
     *   xmm0 = [s0+s2, s1+s3]
     *   vhaddpd -> both halves contain (s0+s1+s2+s3); low half is the result.
     */
.Lreduce:
    vzeroupper
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
