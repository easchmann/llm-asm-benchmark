.section .text
.globl dot
.type dot, @function
dot:
    /* System V AMD64 ABI:
     *   rdi = n (long)
     *   rsi = x (const double *)
     *   rdx = y (const double *)
     * Return: xmm0 = double
     *
     * Registers used:
     *   rax = n rounded down to multiple of 4
     *   rcx = element index i (initialized to 0)
     *   ymm0 = vector accumulator (4 partial sums)
     *   ymm1, ymm2 = temporaries for vector loads/math
     *   xmm1 = temporary for reduction / scalar math
     */

    /* Initialize index to 0 */
    xorq     %rcx, %rcx

    /* Clear vector accumulator */
    vxorpd   %ymm0, %ymm0, %ymm0

    /* If n < 4, skip vector loop entirely */
    cmpq     $3, %rdi
    jbe      .L_scalar_entry

    /* rax = n & -4 (largest multiple of 4 <= n) */
    movq     %rdi, %rax
    andq     $-4, %rax

.L_vector_loop:
    /* Load 4 doubles from x and y (unaligned) */
    vmovupd  (%rsi,%rcx,8), %ymm1
    vmovupd  (%rdx,%rcx,8), %ymm2
    /* Multiply */
    vmulpd   %ymm2, %ymm1, %ymm1
    /* Accumulate */
    vaddpd   %ymm1, %ymm0, %ymm0

    /* Advance by 4 elements */
    addq     $4, %rcx
    cmpq     %rax, %rcx
    jne      .L_vector_loop

    /* Reduce 4 partial sums in ymm0 to a single scalar in xmm0 */
    /* xmm1 = upper 128 bits of ymm0 (lanes 2,3) */
    vextractf128 $1, %ymm0, %xmm1
    /* xmm0 = lower 128 bits + upper 128 bits (lanes 0+2, 1+3) */
    vaddpd   %xmm1, %xmm0, %xmm0
    /* Horizontal add: xmm0 = [sum, sum] */
    vhaddpd  %xmm0, %xmm0, %xmm0
    /* Low 64 bits of xmm0 now hold the vector sum */

.L_scalar_entry:
    /* Scalar loop for remaining n % 4 elements */
    cmpq     %rdi, %rcx
    jae      .L_done

.L_scalar_loop:
    vmovsd   (%rsi,%rcx,8), %xmm1
    vmovsd   (%rdx,%rcx,8), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

    incq     %rcx
    cmpq     %rdi, %rcx
    jne      .L_scalar_loop

.L_done:
    vzeroupper
    ret

.size dot, .-dot
