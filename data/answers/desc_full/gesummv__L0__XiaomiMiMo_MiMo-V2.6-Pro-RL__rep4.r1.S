/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * A and B are row-major n x n matrices, tmp/x/y have n elements.
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * sum_j B[i][j] * x[j]
 *
 * Row handling
 *   rbx = 8*n  (row stride in bytes)
 *   r13 = base pointer of the current A row, r14 = current B row,
 *   r12 = base pointer of x, rcx = tmp, r9 = y.
 *   Inside a row, rsi/rdx/r8 are scratch pointers that walk the row;
 *   their final position is NOT used.  After each row only the row
 *   bases r13/r14 advance by one row (rbx bytes).  (In the earlier
 *   version the per-row scratch pointers were advanced *and* a full
 *   row stride was added, which stepped two rows at a time and made
 *   every row except the first read the wrong data.)
 *
 * Inner loop: AVX2, 8 columns / iteration with two accumulators per
 * matrix, then a 4-wide step and a scalar tail.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        testq   %rdi, %rdi              # n <= 0 -> nothing to do
        jle     .Lempty

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        leaq    (,%rdi,8), %rbx         # rbx = row stride = 8*n
        movq    %rsi, %r13              # A row base
        movq    %rdx, %r14              # B row base
        movq    %r8,  %r12              # x  base

        vmovapd %xmm0, %xmm14           # alpha
        vmovapd %xmm1, %xmm15           # beta

        movq    %rdi, %rax              # rows remaining

        .p2align 4
.Lrow:
        movq    %r13, %rsi              # scan pointer for A row
        movq    %r14, %rdx              # scan pointer for B row
        movq    %r12, %r8               # scan pointer for x
        movq    %rbx, %rdi              # bytes left in this row

        vxorpd  %ymm2, %ymm2, %ymm2     # sumA, accumulator 0
        vxorpd  %ymm4, %ymm4, %ymm4     # sumA, accumulator 1
        vxorpd  %ymm3, %ymm3, %ymm3     # sumB, accumulator 0
        vxorpd  %ymm5, %ymm5, %ymm5     # sumB, accumulator 1
        vxorpd  %ymm12, %ymm12, %ymm12  # scalar tail of sumA
        vxorpd  %ymm13, %ymm13, %ymm13  # scalar tail of sumB

        cmpq    $64, %rdi               # at least 8 columns?
        jb      .Lvec4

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
        subq    $64, %rdi
        cmpq    $64, %rdi
        jae     .Lloop8

.Lvec4:
        cmpq    $32, %rdi               # at least 4 columns left?
        jb      .Lscalar
        vmovupd (%rsi), %ymm6
        vmovupd (%rdx), %ymm8
        vmovupd (%r8), %ymm10
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        addq    $32, %rsi
        addq    $32, %rdx
        addq    $32, %r8
        subq    $32, %rdi

.Lscalar:
        testq   %rdi, %rdi              # 0..3 columns left
        jz      .Lreduce

        .p2align 4
.Lscalarloop:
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
        subq    $8, %rdi
        jnz     .Lscalarloop

.Lreduce:
        # horizontal reduction of the vector accumulators
        vaddpd  %ymm4, %ymm2, %ymm2     # sumA: 4 lanes
        vaddpd  %ymm5, %ymm3, %ymm3     # sumB: 4 lanes
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm3, %xmm8
        vaddpd  %xmm6, %xmm2, %xmm2     # 2 lanes
        vaddpd  %xmm8, %xmm3, %xmm3     # 2 lanes
        vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = sumA of vector part
        vhaddpd %xmm3, %xmm3, %xmm3     # lane0 = sumB of vector part
        vaddsd  %xmm12, %xmm2, %xmm2    # + scalar tail
        vaddsd  %xmm13, %xmm3, %xmm3    # + scalar tail

        # tmp[i] = sumA ; y[i] = alpha*tmp[i] + beta*sumB
        vmovsd  %xmm2, (%rcx)
        vmulsd  %xmm14, %xmm2, %xmm6    # alpha * tmp[i]
        vmulsd  %xmm15, %xmm3, %xmm8    # beta  * sumB
        vaddsd  %xmm8, %xmm6, %xmm6
        vmovsd  %xmm6, (%r9)

        # next row: advance the row bases and the output pointers
        addq    %rbx, %r13
        addq    %rbx, %r14
        addq    $8, %rcx
        addq    $8, %r9
        decq    %rax
        jnz     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

.Lempty:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
