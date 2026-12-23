.section .text
.globl dot
.type dot, @function
dot:
    /* Arguments:
     *   RDI = n (long)
     *   RSI = x (const double*)
     *   RDX = y (const double*)
     * Return: XMM0 = double
     */

    movq    %rdi, %rcx

    /* Initialize 4 YMM accumulators to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Scalar accumulator for remainder 0-3 elements */
    vxorpd  %xmm6, %xmm6, %xmm6

    /* Check if we have at least 16 elements (4 YMM vectors) */
    cmpq    $16, %rcx
    jl      .L_remainder_4

.L_main_loop:
    /* Process 16 doubles (4 YMM vectors) per iteration */
    /* Vector 0 */
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    /* Vector 1 */
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    /* Vector 2 */
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    /* Vector 3 */
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    /* Advance pointers by 16 doubles = 128 bytes */
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    cmpq    $16, %rcx
    jge     .L_main_loop

.L_remainder_4:
    /* Handle remaining elements in chunks of 4 (one YMM vector) */
    cmpq    $4, %rcx
    jl      .L_scalar_cleanup

.L_loop_4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0     /* Accumulate into first accumulator */

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .L_loop_4

.L_scalar_cleanup:
    /* Handle remaining 0-3 elements with scalar instructions */
    testq   %rcx, %rcx
    jz      .L_hadd

.L_scalar_loop:
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6     /* Accumulate in separate xmm6 */

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_loop

.L_hadd:
    /* Horizontal sum of the 4 YMM accumulators (ymm0..ymm3) */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Sum high 128 bits and low 128 bits of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    /* Horizontal add within xmm0: [a,b] -> [a+b, a+b] */
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Add scalar accumulator */
    vaddsd  %xmm6, %xmm0, %xmm0

    /* Result is in low 64 bits of xmm0 */
    ret

.size dot, .-dot
