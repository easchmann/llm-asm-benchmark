/*
 * axpy: y = a*x + y
 * System V AMD64 ABI:
 *   rdi = n (long)
 *   xmm0 = a (double)
 *   rsi = x (const double*)
 *   rdx = y (double*)
 */
.section .text
.globl axpy
.type axpy, @function
axpy:
    /* n is in %rdi, a in %xmm0, x in %rsi, y in %rdx */
    movq    %rdi, %rax            /* %rax = n */
    andq    $-4, %rax             /* %rax = n rounded down to multiple of 4 (vector loop limit) */

    vbroadcastsd %xmm0, %ymm0     /* Broadcast scalar a to all 4 lanes of %ymm0 */

    xorq    %rcx, %rcx            /* %rcx = element index i = 0 */

    /* Vector loop: process 4 doubles per iteration (256-bit / 4 * 64-bit) */
    /* Test condition before first iteration */
    jmp     .Lvec_check
.Lvec_body:
    vmovupd (%rsi, %rcx, 8), %ymm1     /* Load x[i..i+3] (unaligned) */
    vmulpd  %ymm0, %ymm1, %ymm1        /* %ymm1 = x * a */
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1  /* %ymm1 += y[i..i+3] */
    vmovupd %ymm1, (%rdx, %rcx, 8)     /* Store y[i..i+3] */
    addq    $4, %rcx                  /* i += 4 */
.Lvec_check:
    cmpq    %rax, %rcx
    jl      .Lvec_body

    /* Scalar loop: handle remaining 0..3 elements */
    /* %rcx already holds the first unprocessed index */
    /* Test condition before first iteration */
    jmp     .Lsca_check
.Lsca_body:
    vmulsd  (%rsi, %rcx, 8), %xmm0, %xmm1  /* %xmm1 = a * x[i] (low lane of %ymm0 is a) */
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1  /* %xmm1 += y[i] */
    vmovsd  %xmm1, (%rdx, %rcx, 8)         /* y[i] = %xmm1 */
    incq    %rcx                        /* i += 1 */
.Lsca_check:
    cmpq    %rdi, %rcx
    jl      .Lsca_body

    vzeroupper                /* Clear upper YMM state for legacy SSE compatibility */
    ret

.size axpy, .-axpy
