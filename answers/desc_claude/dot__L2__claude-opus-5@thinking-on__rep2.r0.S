/* call-id: 746970 */
/* double dot(long n, const double *x, const double *y)
 * rdi = n, rsi = x, rdx = y, result in xmm0
 * AVX/AVX2 only (no FMA, no AVX-512)
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        vxorpd  %xmm0, %xmm0, %xmm0      /* acc0 (zeroes full ymm0) */
        vxorpd  %xmm1, %xmm1, %xmm1      /* acc1 */
        vxorpd  %xmm2, %xmm2, %xmm2      /* acc2 */
        vxorpd  %xmm3, %xmm3, %xmm3      /* acc3 */

        xorl    %eax, %eax               /* i = 0 */

        movq    %rdi, %r8
        andq    $-16, %r8                /* n16 = n & ~15 */
        jz      .Lskip16

        .p2align 4
.L16:
        vmovupd   (%rsi,%rax,8), %ymm4
        vmovupd 32(%rsi,%rax,8), %ymm5
        vmovupd 64(%rsi,%rax,8), %ymm6
        vmovupd 96(%rsi,%rax,8), %ymm7

        vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
        vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
        vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
        vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7

        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        cmpq    %r8, %rax
        jb      .L16

.Lskip16:
        /* combine the four accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* 4-element-at-a-time loop */
        movq    %rdi, %r8
        andq    $-4, %r8                 /* n4 = n & ~3 */
        cmpq    %r8, %rax
        jae     .Lskip4

        .p2align 4
.L4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %r8, %rax
        jb      .L4

.Lskip4:
        /* horizontal sum of ymm0 into xmm0 */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* scalar tail */
        cmpq    %rdi, %rax
        jae     .Ldone

        .p2align 4
.Ltail:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
