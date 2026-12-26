/* gesummv: y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y)
 *
 * n     -> %rdi
 * alpha -> %xmm0
 * beta  -> %xmm1
 * A     -> %rsi
 * B     -> %rdx
 * tmp   -> %rcx   (unused, allowed as scratch)
 * x     -> %r8
 * y     -> %r9
 *
 * call-id: 738345
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi
        jle     .Lret                   /* n <= 0 : nothing to do */

        pushq   %rbx

        movq    %rsi, %rax              /* %rax = running row pointer into A */
        movq    %rdx, %rbx              /* %rbx = running row pointer into B */

        movq    %rdi, %r11
        shlq    $3, %r11                /* row stride in bytes = n*8        */

        movq    %rdi, %rsi
        andq    $-8, %rsi               /* n8 = n & ~7                      */
        movq    %rdi, %rdx
        andq    $-4, %rdx               /* n4 = n & ~3                      */

        xorl    %r10d, %r10d            /* i = 0                            */

        .p2align 4
.Lrow:
        vxorpd  %xmm4, %xmm4, %xmm4     /* accA lo */
        vxorpd  %xmm5, %xmm5, %xmm5     /* accB lo */
        vxorpd  %xmm9, %xmm9, %xmm9     /* accA hi */
        vxorpd  %xmm10, %xmm10, %xmm10  /* accB hi */

        xorl    %ecx, %ecx              /* j = 0 */

        testq   %rsi, %rsi
        jz      .Lv4                    /* n < 8 : skip 8-wide body */

        .p2align 4
.Lv8:
        vmovupd (%r8,%rcx,8), %ymm6
        vmovupd 32(%r8,%rcx,8), %ymm7

        vmovupd (%rax,%rcx,8), %ymm8
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4

        vmovupd 32(%rax,%rcx,8), %ymm11
        vmulpd  %ymm7, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9

        vmovupd (%rbx,%rcx,8), %ymm12
        vmulpd  %ymm6, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm5, %ymm5

        vmovupd 32(%rbx,%rcx,8), %ymm13
        vmulpd  %ymm7, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm10, %ymm10

        addq    $8, %rcx
        cmpq    %rsi, %rcx
        jb      .Lv8

.Lv4:
        vaddpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm10, %ymm5, %ymm5

        cmpq    %rdx, %rcx
        jae     .Lhsum                  /* no remaining full 4-block */

        vmovupd (%r8,%rcx,8), %ymm6

        vmovupd (%rax,%rcx,8), %ymm8
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4

        vmovupd (%rbx,%rcx,8), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5

        addq    $4, %rcx

.Lhsum:
        /* horizontal sum of accA (ymm4) -> xmm4 */
        vextractf128 $1, %ymm4, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4

        /* horizontal sum of accB (ymm5) -> xmm5 */
        vextractf128 $1, %ymm5, %xmm7
        vaddpd  %xmm7, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5

        cmpq    %rdi, %rcx
        jae     .Lstore

        .p2align 4
.Lscal:
        vmovsd  (%r8,%rcx,8), %xmm6
        vmovsd  (%rax,%rcx,8), %xmm8
        vmulsd  %xmm6, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4
        vmovsd  (%rbx,%rcx,8), %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscal

.Lstore:
        vmulsd  %xmm0, %xmm4, %xmm4     /* alpha * (A*x)[i] */
        vmulsd  %xmm1, %xmm5, %xmm5     /* beta  * (B*x)[i] */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)

        addq    %r11, %rax
        addq    %r11, %rbx
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow

        vzeroupper
        popq    %rbx
.Lret:
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
