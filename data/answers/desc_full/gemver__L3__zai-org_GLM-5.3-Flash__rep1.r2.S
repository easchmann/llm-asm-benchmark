# gemver -- PolyBench-style kernel.
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64: n -> rdi, alpha -> xmm0, beta -> xmm1, A -> rsi, u1 -> rdx,
#                 v1 -> rcx, u2 -> r8, v2 -> r9, stack args: w, x, y, z
#
# Stack frame (rbp-relative):  +(16) w, +(24) x, +(32) y, +(40) z
# Local slots  (rsp-relative): 0 n, 8 alpha, 16 beta, 24 x, 32 w, 40 y, 48 z

    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # stash size, scalars and data pointers
    movq    %rdi, (%rsp)                # n
    vmovsd  %xmm0, 8(%rsp)              # alpha
    vmovsd  %xmm1, 16(%rsp)             # beta
    movq    16(%rbp), %rax              # w
    movq    %rax, 32(%rsp)
    movq    24(%rbp), %rax              # x
    movq    %rax, 24(%rsp)
    movq    32(%rbp), %rax              # y
    movq    %rax, 40(%rsp)
    movq    40(%rbp), %rax              # z
    movq    %rax, 48(%rsp)

    movq    %rsi, %rbx                  # A
    movq    %rdx, %r12                  # u1
    movq    %rcx, %r13                  # v1
    movq    %r8,  %r14                  # u2
    movq    %r15, %r15                  # (no-op, keep assembler happy not needed)
    movq    %r9,  %r15                  # v2
    movq    (%rsp), %r11                # r11 = n

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Exact evaluation order of the reference:
#   A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
# ------------------------------------------------------------------
    xorl    %r10d, %r10d                # i = 0
.Lp1_row:
    cmpq    %r11, %r10
    jae     .Lp1_end
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rdx         # rdx = &A[i*n]
    vbroadcastsd    (%r12,%r10,8), %ymm2    # u1[i]
    vbroadcastsd    (%r14,%r10,8), %ymm3    # u2[i]
    xorl    %ecx, %ecx                  # j = 0
.Lp1_vec:
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lp1_tail
    vmovupd (%rdx,%rcx,8), %ymm4        # A block
    vmulpd  (%r13,%rcx,8), %ymm2, %ymm5 # u1[i]*v1[j..]
    vaddpd  %ymm5, %ymm4, %ymm4         # A + u1[i]*v1
    vmulpd  (%r15,%rcx,8), %ymm3, %ymm6 # u2[i]*v2[j..]
    vaddpd  %ymm6, %ymm4, %ymm4         # ... + u2[i]*v2
    vmovupd %ymm4, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp1_vec
.Lp1_tail:
    cmpq    %r11, %rcx
    jae     .Lp1_next
    vmovsd  (%rdx,%rcx,8), %xmm4        # A[i][j]
    vmulsd  (%r13,%rcx,8), %xmm2, %xmm5 # u1[i]*v1[j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  (%r15,%rcx,8), %xmm3, %xmm6 # u2[i]*v2[j]
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lp1_tail
.Lp1_next:
    incq    %r10
    jmp     .Lp1_row
.Lp1_end:

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * A[j][i] * y[j]  (updated A, ascending j)
# Done as successive scaled row updates on x: each x[k] receives its
# j-contributions in exactly the reference order (read-modify-write).
# ------------------------------------------------------------------
    vbroadcastsd    16(%rsp), %ymm1        # beta
    xorl    %r10d, %r10d                # j = 0
.Lp2_j:
    cmpq    %r11, %r10
    jae     .Lp2_end
    movq    40(%rsp), %rax              # y
    vbroadcastsd    (%rax,%r10,8), %ymm2    # y[j]
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rdx         # rdx = &A[j*n]
    movq    24(%rsp), %r9               # r9 = x
    xorl    %ecx, %ecx                  # k = 0
.Lp2_vec:
    movq    %r11, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lp2_tail
    vmulpd  %ymm1, (%rdx,%rcx,8), %ymm3 # beta * A[j][k..k+3]
    vmulpd  %ymm2, %ymm3, %ymm3         # * y[j]
    vaddpd  (%r9,%rcx,8), %ymm3, %ymm3  # + x[k..]
    vmovupd %ymm3, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %r11, %rcx
    jae     .Lp2_next
    vmovsd  (%rdx,%rcx,8), %xmm3        # A[j][k]
    vmulsd  %xmm1, %xmm3, %xmm4         # * beta
    vmulsd  %xmm2, %xmm4, %xmm4         # * y[j]
    vaddsd  (%r9,%rcx,8), %xmm4, %xmm4  # + x[k]
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lp2_tail
.Lp2_next:
    incq    %r10
    jmp     .Lp2_j
.Lp2_end:

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]
# ------------------------------------------------------------------
    movq    24(%rsp), %r9               # x
    movq    48(%rsp), %rax              # z
    xorl    %ecx, %ecx
.Lp3_vec:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lp3_tail
    vmovupd (%r9,%rcx,8), %ymm4
    vaddpd  (%rax,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp3_vec
.Lp3_tail:
    cmpq    %r11, %rcx
    jae     .Lp3_end
    vmovsd  (%r9,%rcx,8), %xmm4         # x[k]
    vaddsd  (%rax,%rcx,8), %xmm4, %xmm4 # + z[k]
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lp3_tail
.Lp3_end:

# ------------------------------------------------------------------
# Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]   (x = updated x)
# Accumulator seeded with the original w[i]; each term computed as
# (alpha * A[i][j]) * x[j] in ascending j order -- bit-identical to
# the reference scalar loop, independent of n.
# ------------------------------------------------------------------
    xorl    %r10d, %r10d                # i = 0
.Lp4_row:
    cmpq    %r11, %r10
    jae     .Ldone
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rdx         # rdx = &A[i*n]
    movq    24(%rsp), %r9               # r9 = x
    movq    32(%rsp), %r12              # r12 = w
    vmovsd  (%r12,%r10,8), %xmm4        # acc = w[i]
    xorl    %ecx, %ecx                  # k = 0
.Lp4_k:
    cmpq    %r11, %rcx
    jae     .Lp4_store
    vmovsd  (%rdx,%rcx,8), %xmm3        # A[i][k]
    vmulsd  8(%rsp), %xmm3, %xmm3       # * alpha
    vmulsd  (%r9,%rcx,8), %xmm3, %xmm3  # * x[k]
    vaddsd  %xmm3, %xmm4, %xmm4         # acc += term
    incq    %rcx
    jmp     .Lp4_k
.Lp4_store:
    vmovsd  %xmm4, (%r12,%r10,8)        # w[i] = acc
    incq    %r10
    jmp     .Lp4_row
.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
