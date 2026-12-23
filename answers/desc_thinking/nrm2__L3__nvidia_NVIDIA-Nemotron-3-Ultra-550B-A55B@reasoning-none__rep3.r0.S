.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    /* Function prologue */
    pushq   %rbp
    movq    %rsp, %rbp

    /* Register usage (System V AMD64 ABI):
     * %rdi = n (long)
     * %rsi = x (const double *)
     * Return value in %xmm0
     */

    /* Check if n <= 0 (though problem states n >= 1) */
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Initialize sum to 0.0 */
    xorpd   %xmm0, %xmm0        /* sum0 (low) */
    xorpd   %xmm1, %xmm1        /* sum1 (high) - for accumulation */
    xorpd   %xmm2, %xmm2        /* temp */

    /* Check if we have at least 4 elements for vectorized loop */
    cmpq    $4, %rdi
    jl      .Lscalar_loop_start

    /* Vectorized loop: process 4 elements per iteration (2x double per YMM) */
    /* Use YMM registers for 4 doubles at once */
    vxorpd  %ymm3, %ymm3, %ymm3 /* vsum = 0 */
    vxorpd  %ymm4, %ymm4, %ymm4 /* vsum2 = 0 (for alternating to reduce dependency) */

    movq    %rdi, %rax          /* copy n */
    shrq    $2, %rax            /* n / 4 */
    testq   %rax, %rax
    je      .Lvector_cleanup

.Lvector_loop:
    /* Load 4 doubles (256 bits) from memory */
    vmovupd (%rsi), %ymm0
    vmovupd 32(%rsi), %ymm1

    /* Square the elements */
    vmulpd  %ymm0, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm1, %ymm1

    /* Accumulate into alternating registers to break dependency chain */
    vaddpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm4, %ymm4

    addq    $64, %rsi           /* advance pointer by 4 doubles = 32 bytes * 2 = 64 bytes */
    decq    %rax
    jne     .Lvector_loop

    /* Combine the two partial sums */
    vaddpd  %ymm4, %ymm3, %ymm3

    /* Horizontal add within ymm3 */
    /* Extract high 128 bits and add to low 128 bits */
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3

    /* Now xmm3 has 2 partial sums in low and high 64 bits */
    /* Add them together */
    vmovhlps %xmm3, %xmm4       /* move high 64 bits to low of xmm4 */
    vaddsd  %xmm4, %xmm3, %xmm3 /* scalar add */

    /* Move result to xmm0 for return */
    vmovsd  %xmm3, %xmm0

    /* Handle remaining elements (n % 4) */
    movq    %rdi, %rax
    andq    $3, %rax
    je      .Lsqrt

    /* Setup for scalar cleanup */
    movq    %rdi, %rcx
    andq    $~3, %rcx           /* round down to multiple of 4 */
    leaq    (%rsi,%rcx,8), %rsi /* point to remaining elements */

.Lscalar_cleanup:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rax
    jne     .Lscalar_cleanup

    jmp     .Lsqrt

.Lvector_cleanup:
    /* n < 4, fall through to scalar loop */

.Lscalar_loop_start:
    /* Scalar loop for small n or remainder */
    movq    %rdi, %rax          /* loop counter */
    xorpd   %xmm0, %xmm0        /* sum = 0 */

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rax
    jne     .Lscalar_loop

.Lsqrt:
    /* Compute square root */
    sqrtsd  %xmm0, %xmm0

.Lreturn_zero:
    /* Epilogue */
    popq    %rbp
    ret

.size nrm2, .-nrm2
