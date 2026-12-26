/* axpy:  y += a * x
 *
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi  = n   (element count, n >= 1)
 *   xmm0 = a   (scalar scale factor)
 *   rsi  = x   (input vector, n elements)
 *   rdx  = y   (input/output vector, n elements; does not overlap x)
 *
 * Strategy:
 *   - AVX 256-bit main loop, 4 doubles (32 bytes) per iteration.
 *   - VEX-encoded scalar loop for the remaining n & 3 elements.
 *   - Unaligned loads/stores throughout; no alignment assumptions.
 *   - No FMA (not in the SSE2/AVX/AVX2 allowance), no AVX-512,
 *     no function calls, no callee-saved registers used.
 */

    .text
    .globl  axpy
    .type   axpy, @function
axpy:
    vbroadcastsd %xmm0, %ymm1      /* ymm1 = {a, a, a, a}  (AVX2 reg form) */
    movq    %rdi, %rcx
    andq    $-4, %rcx              /* rcx = n & ~3 = vector-loop bound      */
    xorl    %eax, %eax             /* rax = i = 0                           */

    cmpq    %rcx, %rax
    jae     .Lrem_head             /* n < 4: skip the vector loop           */

    .p2align 4
.Lvec:                             /* ---- 4 doubles per iteration ---- */
    vmovupd (%rsi,%rax,8), %ymm2   /* ymm2 = x[i..i+3]                    */
    vmovupd (%rdx,%rax,8), %ymm3   /* ymm3 = y[i..i+3]                    */
    vmulpd  %ymm1, %ymm2, %ymm2    /* ymm2 = a * x[i..i+3]                */
    vaddpd  %ymm2, %ymm3, %ymm3    /* ymm3 = y[i..i+3] + a * x[i..i+3]    */
    vmovupd %ymm3, (%rdx,%rax,8)   /* y[i..i+3] = result                  */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec

.Lrem_head:
    cmpq    %rdi, %rax
    jae     .Ldone                 /* i == n: no remainder elements       */

    .p2align 4
.Lrem:                             /* ---- n & 3 leftovers, 1 per iter ---- */
    vmovsd  (%rsi,%rax,8), %xmm2   /* xmm2 = x[i]                         */
    vmulsd  %xmm0, %xmm2, %xmm2    /* xmm2 = a * x[i]  (scalar a in xmm0) */
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)   /* y[i] = y[i] + a * x[i]              */
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lrem

.Ldone:
    vzeroupper                     /* clear dirty upper ymm state         */
    ret
    .size   axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
