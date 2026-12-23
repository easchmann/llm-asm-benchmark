# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Computes:
#   1) A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   2) x[i]    += beta * sum_j A[j][i]*y[j]   (A^T y), then x[i] += z[i]
#   3) w[i]    += alpha * sum_j A[i][j]*x[j]  (with updated x)
#
# GNU assembler, AT&T syntax, System V AMD64, uses AVX/AVX2 only.

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbx
        pushq   %rbp

        # stack arguments (return addr at 48(%rsp) after pushes):
        # w at 56, x at 64, y at 72, z at 80
        movq    56(%rsp), %r11          # r11 = w
        movq    64(%rsp), %r10          # r10 = x
        movq    72(%rsp), %r12          # r12 = y
        movq    80(%rsp), %r13          # r13 = z

        subq    $32, %rsp
        vmovsd  %xmm0, (%rsp)           # alpha
        vmovsd  %xmm1, 8(%rsp)          # beta

# ---------------------------------------------------------------------
# Phase 1: for i, j: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------------
        movq    %rdi, %r15
        andq    $-4, %r15               # n4 = n & ~3
        xorl    %ebx, %ebx              # i = 0
.Lp1_i:
        vmovsd  (%rdx,%rbx,8), %xmm2    # u1[i]
        vbroadcastsd %xmm2, %ymm2
        vmovsd  (%r8,%rbx,8), %xmm3     # u2[i]
        vbroadcastsd %xmm3, %ymm3
        movq    %rbx, %rax
        imulq   %rdi, %rax              # i*n
        leaq    (%rsi,%rax,8), %rax     # row base = A + i*n
        xorl    %r14d, %r14d            # j = 0
        testq   %r15, %r15
        jz      .Lp1_s_chk
.Lp1_v:
        vmovupd (%rcx,%r14,8), %ymm4    # v1[j..j+3]
        vmovupd (%r9,%r14,8), %ymm5     # v2[j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # u1[i]*v1[j..]
        vmulpd  %ymm3, %ymm5, %ymm5     # u2[i]*v2[j..]
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  (%rax,%r14,8), %ymm4, %ymm6
        vmovupd %ymm6, (%rax,%r14,8)
        addq    $4, %r14
        cmpq    %r15, %r14
        jb      .Lp1_v
.Lp1_s_chk:
        cmpq    %rdi, %r14
        jae     .Lp1_next
.Lp1_s:
        vmovsd  (%rcx,%r14,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%r14,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  (%rax,%r14,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rax,%r14,8)
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lp1_s
.Lp1_next:
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .Lp1_i

# ---------------------------------------------------------------------
# Phase 2: x[i] += beta * sum_j A[j*n+i]*y[j] ; then x[i] += z[i]
#   full blocks of 4 columns accumulated in registers,
#   remaining columns handled scalar.
# ---------------------------------------------------------------------
        movq    %rdi, %r15
        shlq    $3, %r15                # n*8 (row stride in bytes)
        movq    %rdi, %rbp
        andq    $-4, %rbp               # number of full 4-column blocks * 4
        xorl    %ebx, %ebx              # i = 0
        testq   %rbp, %rbp
        jz      .Lp2_tail
.Lp2_b:
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        leaq    (%rsi,%rbx,8), %r14     # column pointer A + i
        xorl    %ecx, %ecx              # j = 0
.Lp2_bj:
        vmovupd (%r14), %ymm1           # A[j*n + i .. i+3]
        vbroadcastsd (%r12,%rcx,8), %ymm2   # y[j]
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %r15, %r14              # next row (stride n doubles)
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lp2_bj
        vbroadcastsd 8(%rsp), %ymm2     # beta
        vmulpd  %ymm2, %ymm0, %ymm0     # * beta
        vaddpd  (%r10,%rbx,8), %ymm0, %ymm1   # + x[i..i+3]
        vaddpd  (%r13,%rbx,8), %ymm1, %ymm1   # + z[i..i+3]
        vmovupd %ymm1, (%r10,%rbx,8)
        addq    $4, %rbx
        cmpq    %rbp, %rbx
        jb      .Lp2_b
.Lp2_tail:
        movq    %rbp, %rbx              # tail columns from n4
.Lp2_t:
        cmpq    %rdi, %rbx
        jae     .Lp3
        vxorpd  %xmm0, %xmm0, %xmm0
        leaq    (%rsi,%rbx,8), %r14
        xorl    %ecx, %ecx
.Lp2_tj:
        vmovsd  (%r14), %xmm2           # A[j*n + i]
        vmulsd  (%r12,%rcx,8), %xmm2, %xmm2   # * y[j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r15, %r14
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lp2_tj
        vmulsd  8(%rsp), %xmm0, %xmm0   # * beta
        vaddsd  (%r10,%rbx,8), %xmm0, %xmm0   # + x[i]
        vaddsd  (%r13,%rbx,8), %xmm0, %xmm0   # + z[i]
        vmovsd  %xmm0, (%r10,%rbx,8)
        incq    %rbx
        jmp     .Lp2_t

# ---------------------------------------------------------------------
# Phase 3: w[i] += alpha * sum_j A[i*n+j]*x[j]   (x already updated)
# ---------------------------------------------------------------------
.Lp3:
        movq    %rdi, %rcx
        andq    $-4, %rcx               # n4
        xorl    %ebx, %ebx              # i = 0
.Lp3_i:
        movq    %rbx, %rax
        imulq   %rdi, %rax              # i*n
        leaq    (%rsi,%rax,8), %rax     # row base
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator
        xorl    %r14d, %r14d            # j = 0
        testq   %rcx, %rcx
        jz      .Lp3_tchk
.Lp3_v:
        vmovupd (%rax,%r14,8), %ymm2    # A[i][j..j+3]
        vmovupd (%r10,%r14,8), %ymm3    # x[j..j+3]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r14
        cmpq    %rcx, %r14
        jb      .Lp3_v
        vextractf128 $1, %ymm0, %xmm2   # high lanes
        vaddpd  %xmm0, %xmm2, %xmm2     # (l0+l2, l1+l3)
        vhaddpd %xmm2, %xmm2, %xmm2     # total in lane 0
        vaddsd  %xmm2, %xmm1, %xmm1
.Lp3_tchk:
        cmpq    %rdi, %r14
        jae     .Lp3_fin
.Lp3_s:
        vmovsd  (%rax,%r14,8), %xmm2
        vmulsd  (%r10,%r14,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lp3_s
.Lp3_fin:
        vmulsd  (%rsp), %xmm1, %xmm1    # * alpha
        vaddsd  (%r11,%rbx,8), %xmm1, %xmm1   # + w[i]
        vmovsd  %xmm1, (%r11,%rbx,8)
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .Lp3_i

        vzeroupper
        addq    $32, %rsp
        popq    %rbp
        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret
        .size   gemver, .-gemver
