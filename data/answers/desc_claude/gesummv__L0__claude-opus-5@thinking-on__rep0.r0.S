/* gesummv: y = alpha*(A*x) + beta*(B*x)
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * SysV AMD64:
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
        pushq   %rbx

        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %rbx
        shlq    $3, %rbx                /* rbx = row stride in bytes = n*8 */
        movq    %rdi, %r11              /* r11 = i counter (rows left)     */

        .p2align 4
.Lrow:
        /* accumulators: ymm2/ymm4 for A*x, ymm3/ymm5 for B*x */
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5

        xorq    %rax, %rax              /* rax = byte offset into row / x  */
        movq    %rdi, %r10              /* r10 = elements remaining        */

        cmpq    $8, %r10
        jl      .Lred8

        .p2align 4
.Lv8:
        vmovupd (%r8,%rax), %ymm6
        vmovupd 32(%r8,%rax), %ymm7

        vmulpd  (%rsi,%rax), %ymm6, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmulpd  32(%rsi,%rax), %ymm7, %ymm9
        vaddpd  %ymm9, %ymm4, %ymm4

        vmulpd  (%rdx,%rax), %ymm6, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmulpd  32(%rdx,%rax), %ymm7, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5

        addq    $64, %rax
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Lv8

.Lred8:
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3

        cmpq    $4, %r10
        jl      .Lhoriz

        vmovupd (%r8,%rax), %ymm6
        vmulpd  (%rsi,%rax), %ymm6, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmulpd  (%rdx,%rax), %ymm6, %ymm9
        vaddpd  %ymm9, %ymm3, %ymm3

        addq    $32, %rax
        subq    $4, %r10

.Lhoriz:
        /* horizontal reduction of both accumulators to scalars */
        vextractf128 $1, %ymm2, %xmm6
        vaddpd  %xmm6, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm7, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

        testq   %r10, %r10
        jz      .Lfin

        .p2align 4
.Lscal:
        vmovsd  (%r8,%rax), %xmm6
        vmulsd  (%rsi,%rax), %xmm6, %xmm8
        vaddsd  %xmm8, %xmm2, %xmm2
        vmulsd  (%rdx,%rax), %xmm6, %xmm9
        vaddsd  %xmm9, %xmm3, %xmm3
        addq    $8, %rax
        decq    %r10
        jnz     .Lscal

.Lfin:
        vmovsd  %xmm2, (%rcx)           /* tmp[i] = A row dot x  */
        vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i]        */
        vmulsd  %xmm1, %xmm3, %xmm3     /* beta  * (B row dot x) */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %rcx
        addq    $8, %r9
        addq    %rbx, %rsi
        addq    %rbx, %rdx

        decq    %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
