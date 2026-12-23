# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes: x1 += A*y_1 and x2 += A^T*y_2
# A is n x n row-major: A[i][j] = A[i*n + j]
#
# GNU as, AT&T syntax, System V AMD64. Uses AVX/AVX2 (no AVX-512, no FMA).

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save arguments in callee-saved registers
        movq    %rdi, %rbx              # rbx = n
        movq    %rsi, %r12              # r12 = x1
        movq    %rdx, %r13              # r13 = x2
        movq    %rcx, %r14              # r14 = y_1
        movq    %r8,  %r15              # r15 = y_2
        movq    %r9,  %rbp              # rbp = A

        # Derived constants
        movq    %rbx, %r11
        shlq    $3, %r11                # r11 = 8*n : byte stride between rows of A
        leaq    -16(%rbx), %rsi         # rsi = n-16 (block-loop bound)
        leaq    -4(%rbx),  %rdx         # rdx = n-4  (4-wide tail bound)

        movq    %r12, %rdi              # rdi = x1 cursor (row i)
        movq    %rbp, %r10              # r10 = current row of A
        movq    %rbx, %rcx              # rcx = outer iteration counter

# ------------------------------------------------------------------
# Phase P1: x1[i] += dot(A[i][*], y1)   for i = 0 .. n-1
# ------------------------------------------------------------------
.Lp1_outer:
        vxorpd  %ymm0, %ymm0, %ymm0     # accumulators (4 independent lanes-sets)
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar remainder accumulator
        xorq    %rax, %rax              # j = 0

.Lp1_blk:                               # blocks of 16 doubles
        cmpq    %rsi, %rax
        jg      .Lp1_tail4
        vmovupd (%r14,%rax,8), %ymm6
        vmulpd  (%r10,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        vmovupd 32(%r14,%rax,8), %ymm6
        vmulpd  32(%r10,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd 64(%r14,%rax,8), %ymm6
        vmulpd  64(%r10,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 96(%r14,%rax,8), %ymm6
        vmulpd  96(%r10,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        addq    $16, %rax
        jmp     .Lp1_blk

.Lp1_tail4:                             # blocks of 4 doubles
        cmpq    %rdx, %rax
        jg      .Lp1_scal
        vmovupd (%r14,%rax,8), %ymm7
        vmulpd  (%r10,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .Lp1_tail4

.Lp1_scal:                              # remaining 0..3 elements
        cmpq    %rbx, %rax
        jge     .Lp1_red
        movsd   (%r10,%rax,8), %xmm7
        mulsd   (%r14,%rax,8), %xmm7
        addsd   %xmm7, %xmm5
        incq    %rax
        jmp     .Lp1_scal

.Lp1_red:                               # horizontal sum -> dot product
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vextractf128 $0x1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # low double = full sum
        vaddsd  %xmm5, %xmm0, %xmm0     # add scalar remainder
        vaddsd  (%rdi), %xmm0, %xmm0    # x1[i] += dot
        vmovsd  %xmm0, (%rdi)
        addq    %r11, %r10              # next row of A
        addq    $8, %rdi                # next element of x1
        decq    %rcx
        jnz     .Lp1_outer

# ------------------------------------------------------------------
# Phase P2: x2[j] += y2[i] * A[i][j]   for i = 0 .. n-1
# (row-oriented computation of x2 += A^T * y2, all accesses contiguous)
# ------------------------------------------------------------------
        movq    %rbp, %r10              # r10 = current row of A (reset)
        movq    %rbx, %rcx              # rcx = outer iteration counter

.Lp2_outer:
        vbroadcastsd (%r15), %ymm6       # ymm6 = {y2[i], y2[i], y2[i], y2[i]}
        addq    $8, %r15                # advance y2 cursor
        movq    %r13, %r9               # r9 = x2 cursor (reset each row)
        xorq    %rax, %rax              # j = 0

.Lp2_blk:                               # blocks of 16 doubles
        cmpq    %rsi, %rax
        jg      .Lp2_tail4
        vmovupd (%r10,%rax,8), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  (%r9,%rax,8), %ymm7, %ymm7
        vmovupd %ymm7, (%r9,%rax,8)
        vmovupd 32(%r10,%rax,8), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  32(%r9,%rax,8), %ymm7, %ymm7
        vmovupd %ymm7, 32(%r9,%rax,8)
        addq    $8, %rax
        jmp     .Lp2_blk

.Lp2_tail4:                             # blocks of 4 doubles
        cmpq    %rdx, %rax
        jg      .Lp2_scal
        vmovupd (%r10,%rax,8), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  (%r9,%rax,8), %ymm7, %ymm7
        vmovupd %ymm7, (%r9,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_tail4

.Lp2_scal:                              # remaining 0..3 elements
        cmpq    %rbx, %rax
        jge     .Lp2_next
        movsd   (%r10,%rax,8), %xmm7    # A[i][j]
        mulsd   %xmm6, %xmm7            # * y2[i]
        addsd   (%r9,%rax,8), %xmm7     # + x2[j]
        movsd   %xmm7, (%r9,%rax,8)     # x2[j] = result
        incq    %rax
        jmp     .Lp2_scal

.Lp2_next:
        addq    %r11, %r10              # next row of A
        decq    %rcx
        jnz     .Lp2_outer

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mvt, .-mvt
