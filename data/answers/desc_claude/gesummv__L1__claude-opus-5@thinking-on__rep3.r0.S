/* gesummv: y = alpha*A*x + beta*B*x   (call-id: 789334)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = B
 *   rcx = tmp
 *   r8  = x
 *   r9  = y
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi
        jle     .Lret_nostack

        pushq   %rbx

        movq    %rdi, %r10              /* r10 = n*8  : row stride / tail limit */
        shlq    $3, %r10
        leaq    (%r9,%r10), %rbx        /* rbx = y + n  (end pointer)          */

        movq    %rdi, %r11
        andq    $-8, %r11
        shlq    $3, %r11                /* r11 = (n & ~7)*8 : 8-wide limit     */

        andq    $-4, %rdi
        shlq    $3, %rdi                /* rdi = (n & ~3)*8 : 4-wide limit     */

/* ---------------------------------------------------------------- row loop */
.Lrow:
        vxorpd  %xmm2, %xmm2, %xmm2     /* accA lo */
        vxorpd  %xmm3, %xmm3, %xmm3     /* accB lo */
        vxorpd  %xmm4, %xmm4, %xmm4     /* accA hi */
        vxorpd  %xmm5, %xmm5, %xmm5     /* accB hi */
        xorl    %eax, %eax              /* j (in bytes) */

        cmpq    %r11, %rax
        jae     .Lafter8

        .p2align 4
.Lvec8:
        vmovupd (%r8,%rax), %ymm6
        vmovupd 32(%r8,%rax), %ymm7

        vmovupd (%rsi,%rax), %ymm8
        vmovupd 32(%rsi,%rax), %ymm9
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm7, %ymm9, %ymm9
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm4, %ymm4

        vmovupd (%rdx,%rax), %ymm10
        vmovupd 32(%rdx,%rax), %ymm11
        vmulpd  %ymm6, %ymm10, %ymm10
        vmulpd  %ymm7, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm3, %ymm3
        vaddpd  %ymm11, %ymm5, %ymm5

        addq    $64, %rax
        cmpq    %r11, %rax
        jb      .Lvec8

.Lafter8:
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3

        /* at most one remaining 4-wide block */
        cmpq    %rdi, %rax
        jae     .Lhoriz

        vmovupd (%r8,%rax), %ymm6
        vmovupd (%rsi,%rax), %ymm8
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd (%rdx,%rax), %ymm10
        vmulpd  %ymm6, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        addq    $32, %rax

/* ------------------------------------------------- horizontal reductions */
.Lhoriz:
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm7, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm3, %xmm3

        /* scalar tail (n mod 4 elements) */
        cmpq    %r10, %rax
        jae     .Lfinish

        .p2align 4
.Lscal:
        vmovsd  (%r8,%rax), %xmm6
        vmovsd  (%rsi,%rax), %xmm8
        vmulsd  %xmm6, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm2, %xmm2
        vmovsd  (%rdx,%rax), %xmm9
        vmulsd  %xmm6, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm3, %xmm3
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      .Lscal

.Lfinish:
        vmovsd  %xmm2, (%rcx)           /* tmp[i] = A-row dot x              */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i]                    */
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta  * (B-row dot x)             */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)            /* y[i]                              */

        addq    $8, %rcx
        addq    $8, %r9
        addq    %r10, %rsi
        addq    %r10, %rdx
        cmpq    %rbx, %r9
        jb      .Lrow

        vzeroupper
        popq    %rbx
        ret

.Lret_nostack:
        ret
        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
