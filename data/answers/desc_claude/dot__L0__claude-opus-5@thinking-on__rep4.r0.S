/* dot.S -- double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = x, rdx = y, result in xmm0
 *
 * Strategy: 4 independent YMM accumulators (16 doubles per iteration),
 * then a 4-wide tail, then a scalar tail.  Only SSE2/AVX/AVX2 encodings
 * are used (no FMA, no AVX-512).
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    vxorpd          %xmm0, %xmm0, %xmm0     /* acc0 */
    vxorpd          %xmm1, %xmm1, %xmm1     /* acc1 */
    vxorpd          %xmm2, %xmm2, %xmm2     /* acc2 */
    vxorpd          %xmm3, %xmm3, %xmm3     /* acc3 */

    xorl            %eax, %eax              /* i = 0 */

    testq           %rdi, %rdi
    jle             .Ldone_scalar           /* defensive: n <= 0 -> 0.0 */

    movq            %rdi, %rcx
    subq            $16, %rcx               /* rcx = n - 16 */
    js              .Lreduce_ymm            /* fewer than 16 elements */

    .p2align 4
.Lloop16:
    vmovupd         (%rsi,%rax,8), %ymm4
    vmovupd         32(%rsi,%rax,8), %ymm5
    vmovupd         64(%rsi,%rax,8), %ymm6
    vmovupd         96(%rsi,%rax,8), %ymm7

    vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
    vmulpd          32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd          64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd          96(%rdx,%rax,8), %ymm7, %ymm7

    vaddpd          %ymm4, %ymm0, %ymm0
    vaddpd          %ymm5, %ymm1, %ymm1
    vaddpd          %ymm6, %ymm2, %ymm2
    vaddpd          %ymm7, %ymm3, %ymm3

    addq            $16, %rax
    cmpq            %rcx, %rax              /* i <= n-16 ? */
    jle             .Lloop16

.Lreduce_ymm:
    /* fold the four accumulators into ymm0 */
    vaddpd          %ymm1, %ymm0, %ymm0
    vaddpd          %ymm3, %ymm2, %ymm2
    vaddpd          %ymm2, %ymm0, %ymm0

    /* 4-wide tail */
    movq            %rdi, %rcx
    subq            $4, %rcx                /* rcx = n - 4 */
    js              .Lhsum

    .p2align 4
.Lloop4:
    vmovupd         (%rsi,%rax,8), %ymm4
    vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd          %ymm4, %ymm0, %ymm0
    addq            $4, %rax
    cmpq            %rcx, %rax              /* i <= n-4 ? */
    jle             .Lloop4

.Lhsum:
    /* horizontal sum of ymm0 into xmm0 (scalar low lane) */
    vextractf128    $1, %ymm0, %xmm1
    vaddpd          %xmm1, %xmm0, %xmm0
    vunpckhpd       %xmm0, %xmm0, %xmm1
    vaddsd          %xmm1, %xmm0, %xmm0

.Ldone_scalar:
    /* scalar remainder: while (i < n) */
    cmpq            %rdi, %rax
    jge             .Lret

    .p2align 4
.Lloop1:
    vmovsd          (%rsi,%rax,8), %xmm4
    vmulsd          (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd          %xmm4, %xmm0, %xmm0
    addq            $1, %rax
    cmpq            %rdi, %rax
    jl              .Lloop1

.Lret:
    vzeroupper
    ret

    .size   dot, .-dot
    .section        .note.GNU-stack,"",@progbits
