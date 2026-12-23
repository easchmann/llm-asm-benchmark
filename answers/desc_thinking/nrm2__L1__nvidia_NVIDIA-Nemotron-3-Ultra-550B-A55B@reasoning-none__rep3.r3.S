/*
 * nrm2 - Euclidean norm of a double precision vector
 * double nrm2(long n, const double *x)
 *
 * Calling convention (System V AMD64 ABI):
 *   n  in %rdi
 *   x  in %rsi
 *   return in %xmm0
 *
 * Implementation:
 *   Vectorized inner product with four independent YMM accumulators (32 doubles/iter).
 *   Horizontal reduction at the end. Scalar cleanup for remainder.
 *   Assumes AVX2 support (standard for x86-64-v3 / modern CPUs).
 */

.section .text
.align 32
.globl nrm2
.type nrm2, @function
nrm2:
    /* ------------------------------------------------------------
     * Prologue: Save callee-saved registers we modify.
     * We use rbx, r12, r13, r14, r15.
     * rbp is callee-saved but we don't touch it (no frame pointer needed).
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12            /* r12 = n (loop counter) */
    movq    %rsi, %r13            /* r13 = x (base pointer) */

    testq   %r12, %r12
    jle     .Lreturn_zero         /* n <= 0 (spec says n>=1, but safe guard) */

    /* ------------------------------------------------------------
     * AVX2 Vectorized Loop: 4 YMM accumulators = 32 doubles/iter
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0   /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1   /* acc1 */
    vxorpd  %ymm2, %ymm2, %ymm2   /* acc2 */
    vxorpd  %ymm3, %ymm3, %ymm3   /* acc3 */

    movq    %r12, %rax
    shrq    $5, %rax              /* rax = n / 32 (iterations) */
    testq   %rax, %rax
    jz      .Ltail_setup          /* Less than 32 elements, skip vector loop */

    leaq    (%r13), %r14          /* r14 = current pointer */

.align 32
.Lvector_loop:
    /* Load 4 YMM registers (32 doubles) */
    vmovupd (%r14), %ymm4
    vmovupd 32(%r14), %ymm5
    vmovupd 64(%r14), %ymm6
    vmovupd 96(%r14), %ymm7

    /* Square them */
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    /* Accumulate */
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $32, %r14             /* Advance pointer by 32 doubles (256 bytes) */
    decq    %rax
    jnz     .Lvector_loop

    /* ------------------------------------------------------------
     * Horizontal Reduction of 4 YMM Accumulators -> xmm0 (scalar)
     * ------------------------------------------------------------ */
    vaddpd  %ymm1, %ymm0, %ymm0   /* acc0 += acc1 */
    vaddpd  %ymm2, %ymm0, %ymm0   /* acc0 += acc2 */
    vaddpd  %ymm3, %ymm0, %ymm0   /* acc0 += acc3 */

    /* Reduce YMM to XMM: add high 128 bits to low 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    /* Horizontal add within XMM (4 doubles -> 1 double) */
    vhaddpd %xmm0, %xmm0, %xmm0   /* [a0+a1, a2+a3, ...] */
    vhaddpd %xmm0, %xmm0, %xmm0   /* [sum, ..., ...] */
    /* Result is in low 64 bits of xmm0 */

.Ltail_setup:
    /* Handle remaining elements (n % 32) */
    movq    %r12, %rax
    andq    $31, %rax             /* rax = n % 32 */
    testq   %rax, %rax
    jz      .Lsqrt_done           /* No remainder */

    movq    %rax, %rcx            /* rcx = remainder count */
    /* r14 already points to the next element (or base if vector loop skipped) */
    /* If vector loop skipped, r14 is uninitialized. Fix: use r13 + (n - rem) */
    /* Better: calculate tail pointer explicitly. */
    /* r13 = base, r12 = n. Processed = n - rax. */
    subq    %rax, %r12            /* r12 = processed count */
    leaq    (%r13,%r12,8), %r14   /* r14 = base + processed * 8 */

    vxorpd  %xmm1, %xmm1, %xmm1   /* Scalar accumulator (xmm1) */

.align 16
.Ltail_loop:
    vmovsd  (%r14), %xmm2         /* Load double */
    vmulsd  %xmm2, %xmm2, %xmm2   /* Square */
    vaddsd  %xmm2, %xmm1, %xmm1   /* Accumulate */
    addq    $8, %r14
    decq    %rcx
    jnz     .Ltail_loop

    vaddsd  %xmm1, %xmm0, %xmm0   /* Add tail sum to vector sum */

.Lsqrt_done:
    vsqrtsd %xmm0, %xmm0, %xmm0   /* Square root */
    jmp     .Lreturn

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0

.Lreturn:
    /* --------------------------------------------------------
     * Epilogue: Restore registers
     * ------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size nrm2, .-nrm2
