/* double nrm2(long n, const double *x)
 *
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
 *
 * System V AMD64 ABI:
 *   rdi = n  (>= 1)
 *   rsi = x  (unaligned allowed)
 *   result returned in xmm0.
 *
 * Strategy: AVX 256-bit main loop (4 doubles/iteration), horizontal
 * reduction in XMM, scalar tail for n % 4 elements, hardware vsqrtsd.
 * No external calls, no callee-saved registers touched, no stack use.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    movq    %rdi, %rcx              /* rcx = n */
    andq    $-4, %rcx               /* rcx = n4 = n rounded down to multiple of 4 */
    xorl    %eax, %eax              /* rax = i = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 4 partial sums, all 0.0 */
    testq   %rcx, %rcx
    je      .Ltail_setup            /* n < 4: skip vector loop; xmm0 already 0 */

    .p2align 4
.Lvec_loop:                         /* while (i < n4), 4 elements per iteration */
    vmovupd (%rsi,%rax,8), %ymm1    /* load x[i..i+3], unaligned-safe */
    vmulpd  %ymm1, %ymm1, %ymm1     /* elementwise square */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate into the 4 lanes */
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop              /* exits with rax == n4 exactly */

    /* horizontal reduction: 4 lanes -> one scalar in low double of xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = lanes 2,3 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = {l0+l2, l1+l3} */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1.low = l1+l3 */
    vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0.low = l0+l1+l2+l3 */

.Ltail_setup:                       /* rax is n4 (or 0); finish the rest scalar */
    cmpq    %rdi, %rax
    jae     .Ldone                  /* n was a multiple of 4 */

    .p2align 4
.Ltail_loop:                        /* while (i < n), 1 element per iteration */
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0     /* xmm0.low = sqrt(sum); return value */
    vzeroupper                      /* avoid AVX/SSE transition penalties */
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
