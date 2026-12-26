.section .text
.align 16
.globl dot
.type dot, @function
dot:
.LFB0:
    .cfi_startproc
    /* System V AMD64 ABI:
     *   rdi = n (long)
     *   rsi = x (const double*)
     *   rdx = y (const double*)
     * Return value in xmm0.
     */

    testq   %rdi, %rdi
    jle     .Lreturn_zero

    /* Check 256-bit alignment of both pointers to decide between AVX (aligned) and SSE (unaligned). */
    movq    %rsi, %rax
    orq     %rdx, %rax
    andq    $31, %rax
    jnz     .Lsse_loop                  /* at least one pointer not 32-byte aligned */

    /* ----------------------- AVX aligned path ----------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0         /* sum0 */
    vxorpd  %ymm1, %ymm1, %ymm1         /* sum1 */
    vxorpd  %ymm2, %ymm2, %ymm2         /* sum2 */
    vxorpd  %ymm3, %ymm3, %ymm3         /* sum3 */

    movq    %rdi, %rcx
    shrq    $4, %rcx                    /* rcx = n / 16 */
    testq   %rcx, %rcx
    jz      .Lavx_tail

    /* Unroll 4x: 16 doubles per iteration, 4 ymm registers. */
    .p2align 4
.Lavx_loop:
    vmovapd (%rsi), %ymm4
    vmovapd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovapd 32(%rsi), %ymm4
    vmovapd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovapd 64(%rsi), %ymm4
    vmovapd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovapd 96(%rsi), %ymm4
    vmovapd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lavx_loop

.Lavx_tail:
    /* Combine the four partial sums. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Process remaining elements (0-15) with scalar code. */
    andq    $15, %rdi
    jz      .Lhorizontal_sum

    /* Use xmm registers for the tail to avoid AVX/SSE transition penalties. */
    vzeroupper
    movq    %rdi, %rcx
    xorpd   %xmm0, %xmm0                /* scalar sum in xmm0 */
.Lavx_scalar_tail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lavx_scalar_tail
    jmp     .Lreturn

    /* ----------------------- SSE unaligned path ----------------------- */
    .p2align 4
.Lsse_loop:
    /* Process 2 doubles per iteration using unaligned SSE loads. */
    movq    %rdi, %rcx
    shrq    $1, %rcx                    /* rcx = n / 2 */
    testq   %rcx, %rcx
    jz      .Lsse_tail

    xorpd   %xmm0, %xmm0                /* sum0 */
    xorpd   %xmm1, %xmm1                /* sum1 (second partial for ILP) */
    .p2align 4
.Lsse_loop_body:
    movupd  (%rsi), %xmm2
    mulpd   (%rdx), %xmm2
    addpd   %xmm2, %xmm0

    movupd  16(%rsi), %xmm2
    mulpd   16(%rdx), %xmm2
    addpd   %xmm2, %xmm1

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lsse_loop_body

    addpd   %xmm1, %xmm0                /* combine partial sums */

.Lsse_tail:
    testb   $1, %dil
    jz      .Lhorizontal_sum
    /* One element left */
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0

    /* Horizontal sum of xmm0 (two doubles). */
.Lhorizontal_sum:
    vhaddpd %xmm0, %xmm0, %xmm0         /* xmm0[0] += xmm0[1] */
    jmp     .Lreturn

.Lreturn_zero:
    xorpd   %xmm0, %xmm0

.Lreturn:
    vzeroupper
    ret
    .cfi_endproc
.LFE0:
.size dot, .-dot
