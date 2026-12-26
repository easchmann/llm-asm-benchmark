/* double dot(long n, const double *x, const double *y)
 *
 * Compute the dot product of two double arrays using AVX2.
 * Returns sum_{i=0}^{n-1} x[i] * y[i].
 *
 * Calling convention (System V AMD64 ABI):
 *   rdi = n (long)
 *   rsi = x (const double *)
 *   rdx = y (const double *)
 *   xmm0 = return value (double)
 */
.section .text
.align 16
.globl dot
.type dot, @function

dot:
    /* ------------------------------------------------------------
     * Argument setup and loop count computation
     * ------------------------------------------------------------ */
    mov     rax, rdi            # rax = n
    shr     rax, 2              # rax = n_vec = n / 4 (number of 256-bit vectors)
    and     rcx, rdi, 3         # rcx = n_rem = n & 3  (scalar remainder 0..3)

    /* ------------------------------------------------------------
     * Vector accumulators (ymm0..ymm3) cleared to zero
     * ------------------------------------------------------------ */
    vxorpd  ymm0, ymm0, ymm0
    vxorpd  ymm1, ymm1, ymm1
    vxorpd  ymm2, ymm2, ymm2
    vxorpd  ymm3, ymm3, ymm3

    /* ------------------------------------------------------------
     * Main loop: process 4 vectors (16 doubles) per iteration
     * ------------------------------------------------------------ */
    test    rax, rax
    jz      .L_vec_remainder    # no full vectors at all

    mov     r8, rax             # r8 = n_vec
    shr     r8, 2               # r8 = n_vec / 4  (unroll iterations)
    jz      .L_vec_remainder    # fewer than 4 vectors -> skip unrolled loop

    .align 16
.L_unrolled_loop:
    /* Load 4 vectors from x and 4 from y */
    vmovupd ymm4,  [rsi]
    vmovupd ymm5,  [rsi + 32]
    vmovupd ymm6,  [rsi + 64]
    vmovupd ymm7,  [rsi + 96]

    vmovupd ymm8,  [rdx]
    vmovupd ymm9,  [rdx + 32]
    vmovupd ymm10, [rdx + 64]
    vmovupd ymm11, [rdx + 96]

    /* Multiply and accumulate into independent accumulators */
    vmulpd  ymm4, ymm4, ymm8
    vmulpd  ymm5, ymm5, ymm9
    vmulpd  ymm6, ymm6, ymm10
    vmulpd  ymm7, ymm7, ymm11

    vaddpd  ymm0, ymm0, ymm4
    vaddpd  ymm1, ymm1, ymm5
    vaddpd  ymm2, ymm2, ymm6
    vaddpd  ymm3, ymm3, ymm7

    /* Advance pointers by 128 bytes (4 vectors * 32 bytes) */
    add     rsi, 128
    add     rdx, 128

    dec     r8
    jnz     .L_unrolled_loop

    /* ------------------------------------------------------------
     * Remainder vector loop: handle n_vec % 4 vectors (0..3)
     * ------------------------------------------------------------ */
.L_vec_remainder:
    and     rax, 3              # rax = n_vec & 3
    jz      .L_reduce           # no remainder vectors

    /* Use ymm4 as a single accumulator for the tail vectors */
    vxorpd  ymm4, ymm4, ymm4
.L_tail_vec_loop:
    vmovupd ymm5, [rsi]
    vmovupd ymm6, [rdx]
    vmulpd  ymm5, ymm5, ymm6
    vaddpd  ymm4, ymm4, ymm5

    add     rsi, 32
    add     rdx, 32
    dec     rax
    jnz     .L_tail_vec_loop

    /* Add the tail accumulator to the main accumulators */
    vaddpd  ymm0, ymm0, ymm4

    /* ------------------------------------------------------------
     * Horizontal reduction of ymm0..ymm3 -> xmm0[0]
     * ------------------------------------------------------------ */
.L_reduce:
    vaddpd  ymm0, ymm0, ymm1    # ymm0 += ymm1
    vaddpd  ymm2, ymm2, ymm3    # ymm2 += ymm3
    vaddpd  ymm0, ymm0, ymm2    # ymm0 += ymm2  (now holds 4 partial sums)

    /* Extract high 128 bits and add to low 128 bits */
    vextractf128 xmm1, ymm0, 1  # xmm1 = ymm0[255:128]
    vaddpd  xmm0, xmm0, xmm1    # xmm0 = ymm0[127:0] + xmm1

    /* Horizontal add within xmm0: xmm0[0] += xmm0[1] */
    vhaddpd xmm0, xmm0, xmm0    # xmm0[0] = sum of all 4 doubles

    /* ------------------------------------------------------------
     * Scalar remainder loop: handle n_rem elements (0..3)
     * ------------------------------------------------------------ */
    test    rcx, rcx
    jz      .L_done

    .align 4
.L_scalar_loop:
    vmovsd  xmm1, [rsi]         # load x[i]
    vmovsd  xmm2, [rdx]         # load y[i]
    vmulsd  xmm1, xmm1, xmm2    # xmm1 = x[i] * y[i]
    vaddsd  xmm0, xmm0, xmm1    # accumulate

    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .L_scalar_loop

.L_done:
    ret

.size dot, .-dot
