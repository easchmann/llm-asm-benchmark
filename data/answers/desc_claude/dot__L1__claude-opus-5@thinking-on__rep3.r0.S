/* dot product: double dot(long n, const double *x, const double *y)
 * call-id: 483627
 * System V AMD64: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* four independent accumulators (upper halves zeroed by VEX) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        xorl    %eax, %eax              /* i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        movq    %rdi, %rcx
        andq    $-16, %rcx              /* limit16 = n & ~15 */
        testq   %rcx, %rcx
        jz      .Lafter16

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
        cmpq    %rcx, %rax
        jb      .Lloop16

.Lafter16:
        /* fold the four accumulators into ymm0 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* ---- 4 doubles per iteration ---- */
        movq    %rdi, %rcx
        andq    $-4, %rcx               /* limit4 = n & ~3 */
        cmpq    %rcx, %rax
        jae     .Lhoriz

.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lhoriz:
        /* horizontal sum of ymm0 -> xmm0 (scalar) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar tail ---- */
.Ltail:
        cmpq    %rdi, %rax
        jae     .Ldone
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
