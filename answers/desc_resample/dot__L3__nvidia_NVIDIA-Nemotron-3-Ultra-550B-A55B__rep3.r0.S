.section .text
.globl dot
.type dot, @function
dot:
    /* 
     * double dot(long n, const double *x, const double *y)
     * RDI = n, RSI = x, RDX = y
     * Return value in XMM0
     */

    testq   %rdi, %rdi
    jz      .L_return_zero          /* n == 0 (should not happen per spec) */

    cmpq    $4, %rdi
    jl      .L_scalar_loop          /* n < 4, handle with scalar/SSE */

    /* --- AVX2 main loop: process 8 doubles (4 per YMM) per iteration --- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1 */

    movq    %rdi, %rcx
    shrq    $3, %rcx                /* rcx = n / 8 */
    jz      .L_avx2_tail            /* n < 8 */

.L_avx2_loop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .L_avx2_loop

    vaddpd  %ymm1, %ymm0, %ymm0     /* combine accumulators */

.L_avx2_tail:
    /* Handle remaining 4 doubles (if n % 8 >= 4) */
    movq    %rdi, %rcx
    andq    $7, %rcx                /* rcx = n % 8 */
    cmpq    $4, %rcx
    jl      .L_hsum_ymm

    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

.L_hsum_ymm:
    /* Horizontal sum of YMM0 -> XMM0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0
    /* Result now in xmm0[63:0] */

    /* --- Remainder loop (0-3 elements) --- */
    andq    $3, %rdi                /* rdi = n % 4 */
    jz      .L_done

    cmpq    $2, %rdi
    jl      .L_scalar_1
    je      .L_sse_2

    /* 3 elements: process 2 with SSE, then 1 scalar */
.L_sse_2:
    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     /* xmm1[63:0] = sum of 2 products */
    vaddsd  %xmm1, %xmm0, %xmm0

    cmpq    $3, %rdi
    jne     .L_done

    /* 3rd element */
    vmovsd  16(%rsi), %xmm1
    vmovsd  16(%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .L_done

.L_scalar_1:
    /* 1 element */
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L_done:
    vzeroupper
    ret

.L_scalar_loop:
    /* Tiny n (1-3): scalar loop */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rcx
.L_scalar_loop_body:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scalar_loop_body
    vzeroupper
    ret

.L_return_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
