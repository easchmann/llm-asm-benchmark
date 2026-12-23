/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta,
 * rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        pushq   %rbx
        pushq   %r12

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r10
        shlq    $3, %r10                /* row stride in bytes = n*8 */

        movq    %rdi, %r12
        andq    $-8, %r12               /* limit for 8-wide main loop */

        xorq    %r11, %r11              /* i = 0 */

.Lrow:
        xorq    %rax, %rax              /* j = 0 */
        vxorpd  %xmm2, %xmm2, %xmm2     /* accA lo */
        vxorpd  %xmm3, %xmm3, %xmm3     /* accA hi */
        vxorpd  %xmm6, %xmm6, %xmm6     /* accB lo */
        vxorpd  %xmm7, %xmm7, %xmm7     /* accB hi */

        cmpq    $0, %r12
        je      .Lblk4

.L8:
        vmovupd (%r8,%rax,8), %ymm4         /* x[j..j+3]   */
        vmovupd 32(%r8,%rax,8), %ymm5       /* x[j+4..j+7] */

        vmovupd (%rsi,%rax,8), %ymm8
        vmovupd 32(%rsi,%rax,8), %ymm9
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3

        vmovupd (%rdx,%rax,8), %ymm8
        vmovupd 32(%rdx,%rax,8), %ymm9
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm7, %ymm7

        addq    $8, %rax
        cmpq    %r12, %rax
        jl      .L8

.Lblk4:
        movq    %rdi, %rbx
        subq    %rax, %rbx
        cmpq    $4, %rbx
        jl      .Lreduce

        vmovupd (%r8,%rax,8), %ymm4
        vmovupd (%rsi,%rax,8), %ymm8
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd (%rdx,%rax,8), %ymm9
        vmulpd  %ymm4, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm6, %ymm6
        addq    $4, %rax

.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm6, %ymm6

        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        vextractf128 $1, %ymm6, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6
        vunpckhpd %xmm6, %xmm6, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6

        /* scalar tail */
        cmpq    %rdi, %rax
        jge     .Lfinish
.Ls:
        vmovsd  (%r8,%rax,8), %xmm4
        vmovsd  (%rsi,%rax,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rdx,%rax,8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm6, %xmm6
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Ls

.Lfinish:
        /* tmp[i] = dot(A row, x)  (scratch, kept for fidelity) */
        vmovsd  %xmm2, (%rcx,%r11,8)

        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i] */
        vmulsd  %xmm1, %xmm6, %xmm6     /* beta  * (B*x)[i] */
        vaddsd  %xmm6, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r11,8)

        addq    %r10, %rsi              /* next row of A */
        addq    %r10, %rdx              /* next row of B */
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
