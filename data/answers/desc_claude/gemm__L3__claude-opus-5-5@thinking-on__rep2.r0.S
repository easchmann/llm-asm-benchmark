# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Computes C = alpha * (A * B) + beta * C, with all matrices row-major.
#
# Register arguments (System V):
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B
#
# Loop order is i-k-j. The j loop uses AVX on 4 doubles at a time,
# followed by a scalar tail for the remaining nj % 4 columns.
# Each term is computed as (alpha * A[i][k]) * B[k][j], then added to C.

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm1, %ymm1        # ymm1 = beta in all 4 lanes
        movq    %rsi, %r10
        andq    $-4, %r10                # r10 = nj rounded down to a multiple of 4
        leaq    0(,%rsi,8), %r14         # r14 = nj * 8 (row stride of B and C)
        leaq    0(,%rdx,8), %r15         # r15 = nk * 8 (row stride of A)

        xorq    %r11, %r11               # i = 0
.Li_loop:
        # Step 1: scale row i of C by beta
        xorq    %r13, %r13               # j = 0
        testq   %r10, %r10
        jz      .Lbeta_tail
.Lbeta_vec:
        vmulpd  (%rcx,%r13,8), %ymm1, %ymm2
        vmovupd %ymm2, (%rcx,%r13,8)
        addq    $4, %r13
        cmpq    %r10, %r13
        jb      .Lbeta_vec
.Lbeta_tail:
        cmpq    %rsi, %r13
        jae     .Lbeta_done
.Lbeta_s:
        vmulsd  (%rcx,%r13,8), %xmm1, %xmm2
        vmovsd  %xmm2, (%rcx,%r13,8)
        incq    %r13
        cmpq    %rsi, %r13
        jb      .Lbeta_s
.Lbeta_done:

        # Step 2: accumulate alpha * A[i][k] * B[k][j] into row i of C
        movq    %r9, %rbx                # rbx = start of row k of B
        xorq    %r12, %r12               # k = 0
.Lk_loop:
        vmulsd  (%r8,%r12,8), %xmm0, %xmm3   # xmm3 = alpha * A[i][k]
        vbroadcastsd %xmm3, %ymm3
        xorq    %r13, %r13               # j = 0
        testq   %r10, %r10
        jz      .Lj_tail
.Lj_vec:
        vmulpd  (%rbx,%r13,8), %ymm3, %ymm4
        vaddpd  (%rcx,%r13,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rcx,%r13,8)
        addq    $4, %r13
        cmpq    %r10, %r13
        jb      .Lj_vec
.Lj_tail:
        cmpq    %rsi, %r13
        jae     .Lj_done
.Lj_s:
        vmulsd  (%rbx,%r13,8), %xmm3, %xmm4
        vaddsd  (%rcx,%r13,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rcx,%r13,8)
        incq    %r13
        cmpq    %rsi, %r13
        jb      .Lj_s
.Lj_done:
        addq    %r14, %rbx               # advance to the next row of B
        incq    %r12
        cmpq    %rdx, %r12
        jb      .Lk_loop

        addq    %r14, %rcx               # advance to the next row of C
        addq    %r15, %r8                # advance to the next row of A
        incq    %r11
        cmpq    %rdi, %r11
        jb      .Li_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
