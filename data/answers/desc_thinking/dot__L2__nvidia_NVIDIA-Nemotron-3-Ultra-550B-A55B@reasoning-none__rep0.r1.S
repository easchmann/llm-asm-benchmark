.section .text
.align 16
.globl dot
.type dot, @function

dot:
    /* System V AMD64 ABI:
     *   n   -> %rdi (long)
     *   x   -> %rsi (const double *)
     *   y   -> %rdx (const double *)
     *   return -> %xmm0 (double)
     *
     * Strategy: AVX2 main loop (4 doubles/iter), SSE2 cleanup for 1-3 remaining elements.
     * No runtime CPUID check; assumes AVX2 baseline (x86-64-v3).
     */

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Save pointers in callee-saved registers to free %rsi/%rdx for loop */
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rdi, %r10            /* save n */

    /* --- AVX2 Main Loop (4 doubles per iteration) --- */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */
    movq    %r10, %rcx
    shrq    $2, %rcx              /* rcx = n / 4 */
    jz      .Lavx_tail            /* n < 4 */

    /* Align pointers for potential aligned loads (optional, vmovupd handles unaligned) */
.Lavx_loop:
    vmovupd (%r8), %ymm1          /* load 4 x */
    vmovupd (%r9), %ymm2          /* load 4 y */
    addq    $32, %r8
    addq    $32, %r9
    vmulpd  %ymm2, %ymm1, %ymm1   /* x * y */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    decq    %rcx
    jnz     .Lavx_loop

.Lavx_tail:
    /* Handle remaining 0-3 elements */
    movq    %r10, %rcx
    andq    $3, %rcx              /* rcx = n % 4 */
    jz      .Lhorizontal_add_avx  /* no tail */

    vzeroupper                    /* Transition AVX->SSE cleanly */

.Lavx_scalar_loop:
    movsd   (%r8), %xmm1
    mulsd   (%r9), %xmm1
    addsd   %xmm1, %xmm0          /* Accumulate into low 64 bits of xmm0 (ymm0 low) */
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lavx_scalar_loop

.Lhorizontal_add_avx:
    /* Reduce ymm0 (4 doubles: a3, a2, a1, a0) -> xmm0 (1 double) */
    vextractf128 $1, %ymm0, %xmm1     /* xmm1 = [a3, a2] */
    vaddpd  %xmm1, %xmm0, %xmm0       /* xmm0 = [a1+a3, a0+a2] */
    vmovapd %xmm0, %xmm1
    vshufpd $1, %xmm0, %xmm1, %xmm1   /* xmm1 = [a0+a2, a1+a3] -> swap halves */
    vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0[0] = (a0+a2) + (a1+a3) */
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
