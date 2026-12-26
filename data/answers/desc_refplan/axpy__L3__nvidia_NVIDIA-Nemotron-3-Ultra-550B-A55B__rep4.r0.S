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
    /* n is in rdi, a in xmm0, x in rsi, y in rdx */
    mov     rax, rdi            /* rax = n */
    and     rax, -4             /* rax = n rounded down to multiple of 4 (vector loop limit) */

    vbroadcastsd ymm0, xmm0     /* Broadcast scalar a to all 4 lanes of ymm0 */

    xor     rcx, rcx            /* rcx = element index i = 0 */

    /* Vector loop: process 4 doubles per iteration (256-bit / 4 * 64-bit) */
    /* Test condition before first iteration */
    jmp     .Lvec_check
.Lvec_body:
    vmovupd ymm1, [rsi + rcx*8]     /* Load x[i..i+3] (unaligned) */
    vmulpd  ymm1, ymm1, ymm0        /* ymm1 = x * a */
    vaddpd  ymm1, ymm1, [rdx + rcx*8] /* ymm1 += y[i..i+3] */
    vmovupd [rdx + rcx*8], ymm1     /* Store y[i..i+3] */
    add     rcx, 4                  /* i += 4 */
.Lvec_check:
    cmp     rcx, rax
    jl      .Lvec_body

    /* Scalar loop: handle remaining 0..3 elements */
    /* rcx already holds the first unprocessed index */
    /* Test condition before first iteration */
    jmp     .Lsca_check
.Lsca_body:
    vmulsd  xmm1, xmm0, [rsi + rcx*8]  /* xmm1 = a * x[i] (low lane of ymm0 is a) */
    vaddsd  xmm1, xmm1, [rdx + rcx*8]  /* xmm1 += y[i] */
    vmovsd  [rdx + rcx*8], xmm1        /* y[i] = xmm1 */
    inc     rcx                        /* i += 1 */
.Lsca_check:
    cmp     rcx, rdi
    jl      .Lsca_body

    vzeroupper                /* Clear upper YMM state for legacy SSE compatibility */
    ret

.size axpy, .-axpy
