/* double dot(long n, const double *x, const double *y)
 *
 * Compute the dot product of two double arrays using AVX2.
 * Returns sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Calling convention (System V AMD64 ABI):
 *   %rdi = n (long)
 *   %rsi = x (const double *)
 *   %rdx = y (const double *)
 *   %xmm0 = return value (double)
 */
.section .text
.align 16
.globl dot
.type dot, @function

dot:
    /* ------------------------------------------------------------
     * Argument setup and loop count computation
     * ------------------------------------------------------------ */
    mov     %rdi, %rax            # %rax = n
    shr     $2, %rax              # %rax = n_vec = n / 4 (number of 256-bit vectors)
    mov     %rdi, %rcx
    and     $3, %rcx              # %rcx = n_rem = n & 3  (scalar remainder 0..3)

    /* ------------------------------------------------------------
     * Vector accumulators (%ymm0..%ymm3) cleared to zero
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* ------------------------------------------------------------
     * Main loop: process 4 vectors (16 doubles) per iteration
     * ------------------------------------------------------------ */
    test    %rax, %rax
    jz      .L_vec_remainder      # no full vectors at all

    mov     %rax, %r8             # %r8 = n_vec
    shr     $2, %r8               # %r8 = n_vec / 4  (unroll iterations)
    jz      .L_vec_remainder      # fewer than 4 vectors -> skip unrolled loop

    .align 16
.L_unrolled_loop:
    /* Load 4 vectors from x and 4 from y */
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmovupd (%rdx), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmovupd 64(%rdx), %ymm10
    vmovupd 96(%rdx), %ymm11

    /* Multiply and accumulate into independent accumulators */
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    /* Advance pointers by 128 bytes (4 vectors * 32 bytes) */
    add     $128, %rsi
    add     $128, %rdx

    dec     %r8
    jnz     .L_unrolled_loop

    /* ------------------------------------------------------------
     * Remainder vector loop: handle n_vec % 4 vectors (0..3)
     * ------------------------------------------------------------ */
.L_vec_remainder:
    and     $3, %rax              # %rax = n_vec & 3
    jz      .L_reduce             # no remainder vectors

    /* Use %ymm4 as a single accumulator for the tail vectors */
    vxorpd  %ymm4, %ymm4, %ymm4
.L_tail_vec_loop:
    vmovupd (%rsi), %ymm5
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jnz     .L_tail_vec_loop

    /* Add the tail accumulator to the main accumulators */
    vaddpd  %ymm4, %ymm0, %ymm0

    /* ------------------------------------------------------------
     * Horizontal reduction of %ymm0..%ymm3 -> %xmm0[0]
     * ------------------------------------------------------------ */
.L_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0    # %ymm0 += %ymm1
    vaddpd  %ymm3, %ymm2, %ymm2    # %ymm2 += %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0    # %ymm0 += %ymm2  (now holds 4 partial sums)

    /* Extract high 128 bits and add to low 128 bits */
    vextractf128 $1, %ymm0, %xmm1  # %xmm1 = %ymm0[255:128]
    vaddpd  %xmm1, %xmm0, %xmm0    # %xmm0 = %ymm0[127:0] + %xmm1

    /* Horizontal add within %xmm0: %xmm0[0] += %xmm0[1] */
    vhaddpd %xmm0, %xmm0, %xmm0    # %xmm0[0] = sum of all 4 doubles

    /* ------------------------------------------------------------
     * Scalar remainder loop: handle n_rem elements (0..3)
     * ------------------------------------------------------------ */
    test    %rcx, %rcx
    jz      .L_done

    .align 4
.L_scalar_loop:
    vmovsd  (%rsi), %xmm1          # load x[i]
    vmovsd  (%rdx), %xmm2          # load y[i]
    vmulsd  %xmm2, %xmm1, %xmm1    # %xmm1 = x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate

    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .L_scalar_loop

.L_done:
    ret

.size dot, .-dot
