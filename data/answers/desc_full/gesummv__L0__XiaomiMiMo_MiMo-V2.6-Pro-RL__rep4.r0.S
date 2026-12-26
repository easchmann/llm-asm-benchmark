/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * A and B are row-major n x n matrices.  For every row i two dot
 * products are formed with x, then
 *      y[i] = alpha * tmp[i] + beta * y[i].
 * The inner loop is vectorised with AVX2 (4 doubles per ymm), using two
 * accumulators per matrix plus a scalar tail; all loads are unaligned-safe.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        testq   %rdi, %rdi              # n <= 0 -> nothing to do
        jle     .Lempty

        pushq   %r12                    # callee-saved: x base pointer
        movq    %r8, %r12               # r12 = x base

        vmovapd %xmm0, %xmm14           # alpha
        vmovapd %xmm1, %xmm15           # beta

        leaq    (,%rdi,8), %r11         # bytes per row = 8*n
        movq    %rdi, %rax              # rows remaining

        .p2align 4
.Lrow:
        # zero the accumulators for this row
        vxorpd  %ymm2, %ymm2, %ymm2     # sumA, accumulator 0
        vxorpd  %ymm4, %ymm4, %ymm4     # sumA, accumulator 1
        vxorpd  %ymm3, %ymm3, %ymm3     # sumB, accumulator 0
        vxorpd  %ymm5, %ymm5, %ymm5     # sumB, accumulator 1
        vxorpd  %ymm12, %ymm12, %ymm12  # scalar tail for A
        vxorpd  %ymm13, %ymm13, %ymm13  # scalar tail for B

        movq    %rdi, %r10              # elements left in this row
        cmpq    $8, %r10
        jb      .Llt8

        .p2align 4
.Lloop8:                                # process 8 columns per pass
        vmovupd (%rsi), %ymm6           # A[j .. j+3]
        vmovupd 32(%rsi), %ymm7         # A[j+4 .. j+7]
        vmovupd (%rdx), %ymm8           # B[j .. j+3]
        vmovupd 32(%rdx), %ymm9         # B[j+4 .. j+7]
        vmovupd (%r8), %ymm10           # x[j .. j+3]
        vmovupd 32(%r8), %ymm11         # x[j+4 .. j+7]

        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm10, %ymm8, %ymm8
        vmulpd  %ymm11, %ymm9, %ymm9

        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm4, %ymm4
        vaddpd  %ymm8, %ymm3, %ymm3
        vaddpd  %ymm9, %ymm5, %ymm5

        addq    $64, %rsi
        addq    $64, %rdx
        addq    $64, %r8
        subq    $8, %r10
        cmpq    $8, %r10
        jae     .Lloop8

.Llt8:
        cmpq    $4, %r10
        jb      .Ltail
        vmovupd (%rsi), %ymm6           # 4 leftover columns
        vmovupd (%rdx), %ymm8
        vmovupd (%r8), %ymm10
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %r8
        subq    $4, %r10

.Ltail:
        testq   %r10, %r10
        jz      .Lreduce

        .p2align 4
.Ltailloop:                             # 1..3 scalar columns
        vmovsd  (%rsi), %xmm6
        vmovsd  (%rdx), %xmm8
        vmovsd  (%r8), %xmm10
        vmulsd  %xmm10, %xmm6, %xmm6
        vmulsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm6, %xmm12, %xmm12
        vaddsd  %xmm8, %xmm13, %xmm13
        addq    $8, %rsi
        addq    $8, %rdx
        addq    $8, %r8
        decq    %r10
        jnz     .Ltailloop

.Lreduce:
        # combine accumulators and reduce to scalars
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm3, %xmm8
        vaddpd  %xmm6, %xmm2, %xmm2
        vaddpd  %xmm8, %xmm3, %xmm3
        vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sumA
        vhaddpd %xmm3, %xmm3, %xmm3     # xmm3[0] = sumB
        vaddsd  %xmm12, %xmm2, %xmm2
        vaddsd  %xmm13, %xmm3, %xmm3

        # tmp[i] = sumA ;  y[i] = alpha * tmp[i] + beta * sumB
        vmovsd  %xmm2, (%rcx)
        vmulsd  %xmm14, %xmm2, %xmm2    # alpha * tmp[i]
        vmulsd  %xmm15, %xmm3, %xmm3    # beta  * y[i]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        # step to the next row (rsi/rdx already advanced by 8*n bytes)
        addq    %r11, %rsi
        addq    %r11, %rdx
        movq    %r12, %r8               # reset x pointer
        addq    $8, %rcx
        addq    $8, %r9
        decq    %rax
        jnz     .Lrow

        vzeroupper
        popq    %r12
        ret

.Lempty:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
