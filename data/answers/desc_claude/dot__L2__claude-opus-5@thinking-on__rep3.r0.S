/* dot.S — double dot(long n, const double *x, const double *y)
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 * AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %xmm0, %xmm0, %xmm0      /* acc0 */
        vxorpd  %xmm1, %xmm1, %xmm1      /* acc1 */
        vxorpd  %xmm2, %xmm2, %xmm2      /* acc2 */
        vxorpd  %xmm3, %xmm3, %xmm3      /* acc3 */

        xorq    %rax, %rax               /* i = 0 */

        /* ---- main loop: 16 doubles per iteration ---- */
        cmpq    $16, %rdi
        jl      .Lblk4

.Lloop16:
        leaq    16(%rax), %rcx
        cmpq    %rdi, %rcx
        jg      .Lblk4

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

        movq    %rcx, %rax
        jmp     .Lloop16

        /* ---- 4 doubles per iteration ---- */
.Lblk4:
        leaq    4(%rax), %rcx
        cmpq    %rdi, %rcx
        jg      .Lreduce

        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        movq    %rcx, %rax
        jmp     .Lblk4

        /* ---- horizontal reduction of the 4 accumulators ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0      /* scalar sum in xmm0 */

        /* ---- scalar tail ---- */
.Ltail:
        cmpq    %rdi, %rax
        jge     .Ldone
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
