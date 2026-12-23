# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *u2, const double *v1, const double *v2, double *w,
#             double *x, const double *y, const double *z)
#
# System V AMD64:
#   n -> rdi, alpha -> xmm0, beta -> xmm1, A -> rsi, u1 -> rdx, v1 -> rcx,
#   u2 -> r8, v2 -> r9, w/x/y/z -> stack args 9..12 at 8/16/24/32(%rsp) on entry.
#
# Computes:
#   1) A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
#   2) x[j] += beta * sum_i A[i][j]*y[i]        (x += beta * A^T y, updated A)
#   3) x[j] += z[j]
#   4) w[i] += alpha * sum_j A[i][j]*x[j]       (dot with updated x)
#
# IMPORTANT: VEX.128 instructions zero the upper 128 bits of the destination
# YMM register.  The dot-product accumulator in step 4 must therefore NOT be
# touched with scalar (VEX.128) arithmetic while its upper lanes still hold
# partial sums; the scalar tail sum is accumulated in a separate register.

        .text
        .globl  gemver
        .type   gemver, @function
        .p2align 4
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              # r15 = n & ~3  (vector column limit)
        andq    $-4, %r15
        leaq    (,%rdi,8), %rbp         # rbp = 8*n (A row stride in bytes)

        movq    56(%rsp), %r10          # w
        movq    64(%rsp), %r11          # x
        movq    72(%rsp), %rbx          # y
        movq    80(%rsp), %r12          # z

# ------------------------------------------------------------------ step 1
# for i: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j],  j = 0..n-1
        xorl    %r14d, %r14d            # i = 0
        movq    %rsi, %r13              # r13 = current row of A
.L1row:
        vbroadcastsd    (%rdx,%r14,8), %ymm2    # u1[i]
        vbroadcastsd    (%r8,%r14,8),  %ymm3    # u2[i]
        xorl    %eax, %eax              # j = 0
.L1vec:
        cmpq    %r15, %rax
        jae     .L1tail
        vmovupd (%rcx,%rax,8), %ymm4    # v1[j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4     # u1[i]*v1[j]
        vmovupd (%r9,%rax,8),  %ymm5    # v2[j..j+3]
        vmulpd  %ymm3, %ymm5, %ymm5     # u2[i]*v2[j]
        vmovupd (%r13,%rax,8), %ymm6    # A[i][j..j+3]
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1vec
.L1tail:
        cmpq    %rdi, %rax
        jae     .L1next
        vmovsd  (%rcx,%rax,8), %xmm4    # v1[j]
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r9,%rax,8),  %xmm5    # v2[j]
        vmulsd  %xmm3, %xmm5, %xmm5
        vmovsd  (%r13,%rax,8), %xmm6    # A[i][j]
        vaddsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        jmp     .L1tail
.L1next:
        addq    %rbp, %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L1row

# ------------------------------------------------------------------ step 2
# for r: t = beta*y[r];  x[c] += t * A[r][c]        (row-by-row => A^T*y)
        xorl    %r14d, %r14d            # r = 0
        movq    %rsi, %r13
.L2row:
        vmulsd  (%rbx,%r14,8), %xmm1, %xmm2     # t = beta * y[r]
        vbroadcastsd    %xmm2, %ymm2
        xorl    %eax, %eax              # c = 0
.L2vec:
        cmpq    %r15, %rax
        jae     .L2tail
        vmovupd (%r13,%rax,8), %ymm3    # A[r][c..c+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # t * A[r][c]
        vmovupd (%r11,%rax,8), %ymm4    # x[c..c+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L2vec
.L2tail:
        cmpq    %rdi, %rax
        jae     .L2next
        vmovsd  (%r13,%rax,8), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%r11,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .L2tail
.L2next:
        addq    %rbp, %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L2row

# ------------------------------------------------------------------ step 3
# for c: x[c] += z[c]
        xorl    %eax, %eax
.L3vec:
        cmpq    %r15, %rax
        jae     .L3tail
        vmovupd (%r11,%rax,8), %ymm3    # x[c..c+3]
        vmovupd (%r12,%rax,8), %ymm4    # z[c..c+3]
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        jmp     .L3vec
.L3tail:
        cmpq    %rdi, %rax
        jae     .L4init
        vmovsd  (%r11,%rax,8), %xmm3
        vmovsd  (%r12,%rax,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        jmp     .L3tail

# ------------------------------------------------------------------ step 4
# for i: w[i] += alpha * dot(A row i, updated x)
.L4init:
        xorl    %r14d, %r14d            # i = 0
        movq    %rsi, %r13
.L4row:
        vxorpd  %ymm4, %ymm4, %ymm4     # 4-lane vector accumulator
        vxorpd  %xmm6, %xmm6, %xmm6     # separate accumulator for scalar tail
        xorl    %eax, %eax              # j = 0
.L4vec:
        cmpq    %r15, %rax
        jae     .L4tail
        vmovupd (%r13,%rax,8), %ymm5    # A[i][j..j+3]
        vmulpd  (%r11,%rax,8), %ymm5, %ymm5     # * x[j..j+3]
        vaddpd  %ymm5, %ymm4, %ymm4
        addq    $4, %rax
        jmp     .L4vec
.L4tail:
        cmpq    %rdi, %rax
        jae     .L4red
        vmovsd  (%r13,%rax,8), %xmm5    # A[i][j]
        vmulsd  (%r11,%rax,8), %xmm5, %xmm5     # * x[j]
        vaddsd  %xmm5, %xmm6, %xmm6     # accumulate in xmm6, NOT in ymm4:
        incq    %rax                    # a VEX.128 write to xmm4 would zero
        jmp     .L4tail                 # ymm4 lanes 2,3 before the reduction
.L4red:
        vextractf128    $1, %ymm4, %xmm5        # lanes 2,3 (saved first)
        vaddpd  %xmm5, %xmm4, %xmm4             # lane0=l0+l2, lane1=l1+l3
        vunpckhpd %xmm4, %xmm4, %xmm5           # lane1
        vaddsd  %xmm5, %xmm4, %xmm4             # dot (vector part)
        vaddsd  %xmm6, %xmm4, %xmm4             # + scalar tail part
        vmulsd  %xmm0, %xmm4, %xmm4             # * alpha
        vaddsd  (%r10,%r14,8), %xmm4, %xmm4     # + w[i]
        vmovsd  %xmm4, (%r10,%r14,8)
        addq    %rbp, %r13
        incq    %r14
        cmpq    %rdi, %r14
        jb      .L4row

# ------------------------------------------------------------------ return
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
