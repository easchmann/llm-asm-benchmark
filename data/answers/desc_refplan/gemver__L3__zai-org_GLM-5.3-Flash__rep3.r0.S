# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2, double *w,
#             double *x, const double *y, const double *z)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, u1=rdx, v1=rcx,
#                 u2=r8, v2=r9, w/x/y/z on the stack (args 9..12).
#
# Computes:
#   1) A[i][j] += u1[i]*v1[j];  A[i][j] += u2[i]*v2[j]
#   2) x[j]    += beta * sum_i A[i][j]*y[i]        (row-by-row, updated A)
#   3) x[j]    += z[j]
#   4) w[i]    += alpha * sum_j A[i][j]*x[j]       (dot with updated x)

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    48(%rsp), %r10          # w
        movq    56(%rsp), %r11          # x
        movq    72(%rsp), %r12          # z
        # y is loaded into rbx after step 1 (rbx is the stride there)

        movq    %rdi, %r15              # n & -4 : vector limit for columns
        andq    $-4, %r15

        leaq    (,%rdi,8), %rbx         # 8*n : row stride of A (bytes)

# ------------------------------------------------------------------ step 1
# for i in 0..n-1:
#   A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
        xorl    %r14d, %r14d            # i = 0
        movq    %rsi, %r13              # r13 = current row of A
.Lrow1:
        vbroadcastsd    (%rdx,%r14,8), %ymm2    # u1[i]
        vbroadcastsd    (%r8,%r14,8),  %ymm3    # u2[i]
        xorl    %eax, %eax              # j = 0
.Lvec1:
        cmpq    %r15, %rax
        jae     .Ltail1
        vmovupd (%rcx,%rax,8), %ymm4    # v1[j..j+3]
        vmovupd (%r9,%rax,8),  %ymm5    # v2[j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # u1[i]*v1[j]
        vmulpd  %ymm3, %ymm5, %ymm5     # u2[i]*v2[j]
        vmovupd (%r13,%rax,8), %ymm6    # A[i][j..j+3]
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lvec1
.Ltail1:
        cmpq    %rdi, %rax
        jae     .Lnext1
        vmovsd  (%rcx,%rax,8), %xmm4    # v1[j]
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%rax,8),  %xmm5    # v2[j]
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r13,%rax,8), %xmm6    # A[i][j]
        vaddsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        jmp     .Ltail1
.Lnext1:
        addq    %rbx, %r13              # next row
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow1

# ------------------------------------------------------------------ step 2
# for r in 0..n-1:
#   t = beta*y[r];  for c: x[c] += t * A[r][c]     (i.e. x += beta * A^T y)
        movq    64(%rsp), %rbx          # y
        leaq    (,%rdi,8), %rdx         # 8*n stride again (rdx now free)
        xorl    %r14d, %r14d            # r = 0
        movq    %rsi, %r13              # r13 = current row of A
.Lrow2:
        vmulsd  (%rbx,%r14,8), %xmm1, %xmm2     # t = beta * y[r]
        vbroadcastsd    %xmm2, %ymm2
        xorl    %eax, %eax              # c = 0
.Lvec2:
        cmpq    %r15, %rax
        jae     .Ltail2
        vmovupd (%r13,%rax,8), %ymm3    # A[r][c..c+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # t * A[r][c]
        vmovupd (%r11,%rax,8), %ymm4    # x[c..c+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Lvec2
.Ltail2:
        cmpq    %rdi, %rax
        jae     .Lnext2
        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r11,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     .Ltail2
.Lnext2:
        addq    %rdx, %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow2

# ------------------------------------------------------------------ step 3
# for c: x[c] += z[c]
        xorl    %eax, %eax
.Lvec3:
        cmpq    %r15, %rax
        jae     .Ltail3
        vmovupd (%r12,%rax,8), %ymm3    # z[c..c+3]
        vaddpd  (%r11,%rax,8), %ymm3, %ymm4     # + x[c..c+3]
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .Lvec3
.Ltail3:
        cmpq    %rdi, %rax
        jae     .Lstep4
        vmovsd  (%r12,%rax,8), %xmm3    # z[c]
        vaddsd  (%r11,%rax,8), %xmm3, %xmm3     # + x[c]
        vmovsd  %xmm3, (%r11,%rax,8)
        incq    %rax
        jmp     .Ltail3

# ------------------------------------------------------------------ step 4
# for i in 0..n-1:
#   w[i] += alpha * dot(A row i, updated x)
.Lstep4:
        xorl    %r14d, %r14d            # i = 0
        movq    %rsi, %r13              # r13 = current row of A
.Lrow4:
        vxorpd  %ymm4, %ymm4, %ymm4     # accumulator
        xorl    %eax, %eax              # j = 0
.Lvec4:
        cmpq    %r15, %rax
        jae     .Ltail4
        vmovupd (%r13,%rax,8), %ymm5    # A[i][j..j+3]
        vmulpd  (%r11,%rax,8), %ymm5, %ymm5     # * x[j..j+3]
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .Lvec4
.Ltail4:
        cmpq    %rdi, %rax
        jae     .Lred4
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  (%r11,%rax,8), %xmm5, %xmm5     # A[i][j] * x[j]
        vaddsd  %xmm5, %xmm4, %xmm4
        incq    %rax
        jmp     .Ltail4
.Lred4:
        # horizontal reduce of 4-lane ymm4
        vextractf128    $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4             # d = sum A[i][j]*x[j]
        vmulsd  %xmm0, %xmm4, %xmm4             # alpha * d
        vaddsd  (%r10,%r14,8), %xmm4, %xmm4     # + w[i]
        vmovsd  %xmm4, (%r10,%r14,8)
        addq    %rdx, %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .Lrow4

# ------------------------------------------------------------------ return
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
