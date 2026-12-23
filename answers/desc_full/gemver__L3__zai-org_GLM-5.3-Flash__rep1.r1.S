# gemver -- PolyBench-style kernel implemented with AVX (no AVX-512, no FMA).
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64: n -> rdi, alpha -> xmm0, beta -> xmm1, A -> rsi, u1 -> rdx,
#                 v1 -> rcx, u2 -> r8, v2 -> r9, stack: w, x, y, z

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
    subq    $24, %rsp                   # local slots: n, beta, alpha

    movq    %rdi, (%rsp)                # n
    vmovsd  %xmm1, 8(%rsp)              # beta
    vmovsd  %xmm0, 16(%rsp)             # alpha

    movq    %rsi, %rbx                  # A
    movq    %rdx, %r12                  # u1
    movq    %rcx, %r13                  # v1
    movq    %r8,  %r14                  # u2
    movq    %r9,  %r15                  # v2
    movq    (%rsp), %r11               # r11 = n

# ------------------------------------------------------------------
# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# ------------------------------------------------------------------
    xorl    %r10d, %r10d                # i = 0
.Lp1_i:
    cmpq    %r11, %r10
    jae     .Lp1_done
    vbroadcastsd    (%r12,%r10,8), %ymm2    # u1[i]
    vbroadcastsd    (%r14,%r10,8), %ymm3    # u2[i]
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rax         # &A[i*n]
    xorl    %ecx, %ecx                  # j = 0
.Lp1_v:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lp1_t
    vmovupd (%rax,%rcx,8), %ymm4        # A
    vmovupd (%r13,%rcx,8), %ymm5        # v1 block
    vmulpd  %ymm5, %ymm2, %ymm6         # u1[i]*v1
    vmovupd (%r15,%rcx,8), %ymm5        # v2 block
    vmulpd  %ymm5, %ymm3, %ymm7         # u2[i]*v2
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp1_v
.Lp1_t:
    cmpq    %r11, %rcx
    jae     .Lp1_next
    vmovsd  (%rax,%rcx,8), %xmm4        # A
    vmovsd  (%r13,%rcx,8), %xmm5        # v1[j]
    vmulsd  %xmm5, %xmm2, %xmm6
    vmovsd  (%r15,%rcx,8), %xmm5        # v2[j]
    vmulsd  %xmm5, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Lp1_t
.Lp1_next:
    incq    %r10
    jmp     .Lp1_i
.Lp1_done:

# ------------------------------------------------------------------
# Phase 2: x[i] += beta * A[j][i] * y[j]
# Implemented as a sequence of scaled row updates on x so that the
# additions to each x[i] still happen in increasing j order.
# ------------------------------------------------------------------
    xorl    %r10d, %r10d                # j = 0
    vbroadcastsd    8(%rsp), %ymm1          # beta
.Lp2_j:
    cmpq    %r11, %r10
    jae     .Lp2_done
    movq    32(%rbp), %rax              # y
    vbroadcastsd    (%rax,%r10,8), %ymm2    # y[j]
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rax         # &A[j*n]
    movq    24(%rbp), %r9               # x
    xorl    %ecx, %ecx                  # k = 0
.Lp2_v:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lp2_t
    vmovupd (%rax,%rcx,8), %ymm3        # A row block
    vmulpd  %ymm1, %ymm3, %ymm4         # * beta
    vmulpd  %ymm2, %ymm4, %ymm4         # * y[j]
    vmovupd (%r9,%rcx,8), %ymm5         # x block
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp2_v
.Lp2_t:
    cmpq    %r11, %rcx
    jae     .Lp2_next
    vmovsd  (%rax,%rcx,8), %xmm3        # A[j*n+k]
    vmulsd  %xmm1, %xmm3, %xmm4         # * beta
    vmulsd  %xmm2, %xmm4, %xmm4         # * y[j]
    vaddsd  (%r9,%rcx,8), %xmm4, %xmm4  # + x[k]
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lp2_t
.Lp2_next:
    incq    %r10
    jmp     .Lp2_j
.Lp2_done:

# ------------------------------------------------------------------
# Phase 3: x[i] += z[i]
# ------------------------------------------------------------------
    movq    24(%rbp), %r9               # x
    movq    40(%rbp), %rax              # z
    xorl    %ecx, %ecx
.Lp3_v:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lp3_t
    vmovupd (%r9,%rcx,8), %ymm4
    vaddpd  (%rax,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lp3_v
.Lp3_t:
    cmpq    %r11, %rcx
    jae     .Lp3_done
    vmovsd  (%r9,%rcx,8), %xmm4         # x[k]
    vaddsd  (%rax,%rcx,8), %xmm4, %xmm4 # + z[k]
    vmovsd  %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .Lp3_t
.Lp3_done:

# ------------------------------------------------------------------
# Phase 4: w[i] += alpha * (A[i][:] . x)
# ------------------------------------------------------------------
    xorl    %r10d, %r10d                # i = 0
.Lp4_i:
    cmpq    %r11, %r10
    jae     .Ldone
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rbx,%rax,8), %rax         # &A[i*n]
    movq    24(%rbp), %r9               # x
    vxorpd  %ymm2, %ymm2, %ymm2         # dot accumulator
    xorl    %ecx, %ecx
.Lp4_v:
    movq    %r11, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lp4_t
    vmovupd (%rax,%rcx,8), %ymm3        # A block
    vmulpd  (%r9,%rcx,8), %ymm3, %ymm5  # * x block
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rcx
    jmp     .Lp4_v
.Lp4_t:
    cmpq    %r11, %rcx
    jae     .Lp4_h
    vmovsd  (%rax,%rcx,8), %xmm3        # A[i][k]
    vmulsd  (%r9,%rcx,8), %xmm3, %xmm4  # * x[k]
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    jmp     .Lp4_t
.Lp4_h:
    vextractf128    $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         # lane 0 = full dot product
    vmulsd  %xmm0, %xmm2, %xmm2         # * alpha
    movq    16(%rbp), %r9               # w
    vaddsd  (%r9,%r10,8), %xmm2, %xmm2  # + w[i]
    vmovsd  %xmm2, (%r9,%r10,8)
    incq    %r10
    jmp     .Lp4_i
.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
