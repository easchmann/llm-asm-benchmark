        .file   "gemver.S"
        .text
        .globl  gemver
        .p2align 4

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register args (SysV):
#   n    -> rdi        alpha -> xmm0      beta  -> xmm1
#   A    -> rsi        u1    -> rdx       v1    -> rcx
#   u2   -> r8         v2    -> r9
# Stack args (at 16(%rbp) after prologue):
#   w -> 16(%rbp)   x -> 24(%rbp)   y -> 32(%rbp)   z -> 40(%rbp)
#
# Callee-saved usage:
#   r14 = n, r13 = A, r12 = loop counter i, rbx = loop counter j
#   xmm14 = alpha, xmm15 = beta (kept across all phases)

gemver:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                # keep rsp 16-byte aligned

        movsd   %xmm0, %xmm14           # alpha
        movsd   %xmm1, %xmm15           # beta

        movq    %rdi, %r14              # n
        movq    %rsi, %r13              # A

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
        xorl    %r12d, %r12d            # i = 0
.L1_row:
        movsd   (%rdx,%r12,8), %xmm2    # u1[i]
        movsd   (%r8,%r12,8),  %xmm3    # u2[i]
        movq    %r12, %r10
        imulq   %r14, %r10              # i * n
        leaq    (%r13,%r10,8), %r11     # &A[i][0]
        xorl    %ebx, %ebx              # j = 0
.L1_col:
        movsd   (%rcx,%rbx,8), %xmm0    # v1[j]
        mulsd   %xmm2, %xmm0            # u1[i]*v1[j]
        movsd   (%r9,%rbx,8),  %xmm1    # v2[j]
        mulsd   %xmm3, %xmm1            # u2[i]*v2[j]
        addsd   %xmm0, %xmm1
        addsd   (%r11), %xmm1           # += A[i][j]
        movsd   %xmm1, (%r11)           # store back
        addq    $8, %r11
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .L1_col

        incq    %r12
        cmpq    %r14, %r12
        jl      .L1_row

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
# ------------------------------------------------------------------
        movq    24(%rbp), %rdi          # x
        movq    32(%rbp), %rsi          # y
        xorl    %r12d, %r12d            # i = 0
        movq    %r14, %r10
        shlq    $3, %r10                # row stride in bytes = 8*n
.L2_row:
        leaq    (%r13,%r12,8), %r11     # &A[0][i]  (start of column i)
        xorps   %xmm0, %xmm0            # acc = 0.0
        xorl    %ebx, %ebx              # j = 0
.L2_col:
        movsd   (%r11), %xmm2           # A[j][i]
        movsd   (%rsi,%rbx,8), %xmm3    # y[j]
        mulsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0            # acc += A[j][i]*y[j]
        addq    %r10, %r11              # advance to A[j+1][i]
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .L2_col

        mulsd   %xmm15, %xmm0           # beta * acc
        movsd   (%rdi,%r12,8), %xmm1    # x[i]
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi,%r12,8)    # x[i] += ...

        incq    %r12
        cmpq    %r14, %r12
        jl      .L2_row

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]
# ------------------------------------------------------------------
        movq    40(%rbp), %rsi          # z
        xorl    %r12d, %r12d            # i = 0
.L3_loop:
        movsd   (%rsi,%r12,8), %xmm0    # z[i]
        movsd   (%rdi,%r12,8), %xmm1    # x[i]
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi,%r12,8)    # x[i] += z[i]
        incq    %r12
        cmpq    %r14, %r12
        jl      .L3_loop

# ------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
# ------------------------------------------------------------------
        movq    16(%rbp), %rsi          # w
        xorl    %r12d, %r12d            # i = 0
.L4_row:
        movq    %r12, %r10
        imulq   %r14, %r10              # i * n
        leaq    (%r13,%r10,8), %r11     # &A[i][0]
        xorps   %xmm0, %xmm0            # acc = 0.0
        xorl    %ebx, %ebx              # j = 0
.L4_col:
        movsd   (%r11,%rbx,8), %xmm1    # A[i][j]
        mulsd   (%rdi,%rbx,8), %xmm1    # * x[j]
        addsd   %xmm1, %xmm0            # acc += A[i][j]*x[j]
        incq    %rbx
        cmpq    %r14, %rbx
        jl      .L4_col

        mulsd   %xmm14, %xmm0           # alpha * acc
        movsd   (%rsi,%r12,8), %xmm1    # w[i]
        addsd   %xmm0, %xmm1
        movsd   %xmm1, (%rsi,%r12,8)    # w[i] += ...

        incq    %r12
        cmpq    %r14, %r12
        jl      .L4_row

# ------------------------------------------------------------------
# Epilogue
# ------------------------------------------------------------------
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemver, . - gemver
