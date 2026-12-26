/* call-id: 893212 */
/* void gesummv(long n, double alpha, double beta,
                const double *A, const double *B,
                double *tmp, const double *x, double *y)

   rdi = n, xmm0 = alpha, xmm1 = beta,
   rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y

   y[i] = alpha * (A[i,:] . x) + beta * (B[i,:] . x)
*/

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        test    %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        movq    %rdi, %rbx
        shlq    $3, %rbx                /* row stride in bytes = n*8 */
        xorq    %r10, %r10              /* i = 0 */

        .p2align 4
.Lrow:
        vxorpd  %ymm4, %ymm4, %ymm4     /* accA0 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* accB0 */
        vxorpd  %ymm8, %ymm8, %ymm8     /* accA1 */
        vxorpd  %ymm9, %ymm9, %ymm9     /* accB1 */

        xorq    %rcx, %rcx              /* j = 0 */
        movq    %rdi, %rax
        andq    $-8, %rax               /* limit for 8-wide loop */
        cmpq    %rax, %rcx
        jge     .Lv4chk

        .p2align 4
.Lvec8:
        vmovupd (%r8,%rcx,8), %ymm3
        vmovupd 32(%r8,%rcx,8), %ymm2
        vmulpd  (%rsi,%rcx,8), %ymm3, %ymm6
        vmulpd  32(%rsi,%rcx,8), %ymm2, %ymm7
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm8, %ymm8
        vmulpd  (%rdx,%rcx,8), %ymm3, %ymm6
        vmulpd  32(%rdx,%rcx,8), %ymm2, %ymm7
        vaddpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm7, %ymm9, %ymm9
        addq    $8, %rcx
        cmpq    %rax, %rcx
        jl      .Lvec8

.Lv4chk:
        vaddpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm5, %ymm5

        movq    %rdi, %rax
        andq    $-4, %rax               /* limit for 4-wide loop */
        cmpq    %rax, %rcx
        jge     .Lreduce

        .p2align 4
.Lvec4:
        vmovupd (%r8,%rcx,8), %ymm3
        vmulpd  (%rsi,%rcx,8), %ymm3, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmulpd  (%rdx,%rcx,8), %ymm3, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvec4

.Lreduce:
        /* horizontal sums of ymm4 and ymm5 into xmm4 / xmm5 (scalar) */
        vextractf128 $1, %ymm4, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4
        vextractf128 $1, %ymm5, %xmm7
        vaddpd  %xmm7, %xmm5, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5

        /* scalar tail */
        cmpq    %rdi, %rcx
        jge     .Lrowend

        .p2align 4
.Lsc:
        vmovsd  (%r8,%rcx,8), %xmm3
        vmulsd  (%rsi,%rcx,8), %xmm3, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vmulsd  (%rdx,%rcx,8), %xmm3, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lsc

.Lrowend:
        vmulsd  %xmm0, %xmm4, %xmm4     /* alpha * (A x)_i */
        vmulsd  %xmm1, %xmm5, %xmm5     /* beta  * (B x)_i */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r10,8)

        addq    %rbx, %rsi              /* next row of A */
        addq    %rbx, %rdx              /* next row of B */
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        popq    %rbx
.Ldone:
        ret
        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
