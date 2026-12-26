/* dot product: double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y, result in xmm0
 *
 * AVX (256-bit) implementation, 4 independent accumulators,
 * 16 elements per unrolled iteration, then 4-wide, then scalar.
 * No FMA used (only SSE2/AVX/AVX2 instructions).
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0 */
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc2 = 0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc3 = 0 */

        xorl    %eax, %eax              /* i = 0 */
        movq    %rdi, %rcx              /* rcx = n */

        subq    $16, %rcx               /* rcx = n - i - 16 */
        js      .Lskip16

        .p2align 4
.Lloop16:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi,%rax,8), %ymm5
        vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
        vaddpd    %ymm5, %ymm1, %ymm1

        vmovupd 64(%rsi,%rax,8), %ymm6
        vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi,%rax,8), %ymm7
        vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        subq    $16, %rcx
        jns     .Lloop16

.Lskip16:
        addq    $16, %rcx               /* rcx = n - i  (elements left) */

        /* fold the four accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        cmpq    $4, %rcx
        jl      .Lreduce

        .p2align 4
.Lloop4:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lloop4

.Lreduce:
        /* horizontal sum of ymm0 -> xmm0 (scalar low lane) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        testq   %rcx, %rcx
        jle     .Ldone

        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rax
        subq    $1, %rcx
        jnz     .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
