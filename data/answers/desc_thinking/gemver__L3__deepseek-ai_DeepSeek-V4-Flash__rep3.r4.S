    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Register usage:
#   %r12 = n
#   %r13 = A
#   %r14 = u1
#   %r15 = v1
#   %rbx = u2
#   %r10 = v2
#   stack: alpha, beta, w, x, y, z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp           # room for locals

    # Save arguments
    movq    %rdi, %r12          # n
    movq    %rdx, %r13          # A
    movq    %rcx, %r14          # u1
    movq    %r8,  %r15          # v1
    movq    %r9,  %rbx          # u2
    movsd   %xmm0, -8(%rbp)     # alpha
    movsd   %xmm1, -16(%rbp)    # beta
    movq    16(%rbp), %r10      # v2
    movq    %r10, -24(%rbp)
    movq    24(%rbp), %r10      # w
    movq    %r10, -32(%rbp)
    movq    32(%rbp), %r10      # x
    movq    %r10, -40(%rbp)
    movq    40(%rbp), %r10      # y
    movq    %r10, -48(%rbp)
    movq    48(%rbp), %r10      # z
    movq    %r10, -56(%rbp)

    # Step 1: A += u1*v1^T + u2*v2^T
    xorq    %rsi, %rsi          # i = 0
.L1_outer:
    cmpq    %r12, %rsi
    jge     .L1_done
    movsd   (%r14,%rsi,8), %xmm2    # u1[i]
    movsd   (%rbx,%rsi,8), %xmm3    # u2[i]
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3
    movq    %rsi, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rdx     # row i of A
    xorq    %rcx, %rcx              # j = 0
.L1_inner:
    cmpq    %r12, %rcx
    jge     .L1_next_i
    movq    %r12, %rdi
    subq    %rcx, %rdi
    cmpq    $4, %rdi
    jl      .L1_scalar
    # Process 4 elements
    vmovupd (%r15,%rcx,8), %ymm4     # v1[j..j+3]
    movq    -24(%rbp), %r10          # load v2 pointer
    vmovupd (%r10,%rcx,8), %ymm5     # v2[j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm8
    vaddpd  (%rdx,%rcx,8), %ymm8, %ymm8
    vmovupd %ymm8, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_inner
.L1_scalar:
    cmpq    %r12, %rcx
    jge     .L1_next_i
    movsd   (%r15,%rcx,8), %xmm4     # v1[j]
    movq    -24(%rbp), %r10
    movsd   (%r10,%rcx,8), %xmm5     # v2[j]
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    addsd   (%rdx,%rcx,8), %xmm5
    movsd   %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .L1_scalar
.L1_next_i:
    incq    %rsi
    jmp     .L1_outer
.L1_done:

    # Step 2: x += beta * A^T * y + z
    xorq    %rsi, %rsi          # i = 0
.L2_outer:
    cmpq    %r12, %rsi
    jge     .L2_done
    xorpd   %xmm0, %xmm0        # sum = 0.0
    xorq    %rcx, %rcx          # j = 0
.L2_inner:
    cmpq    %r12, %rcx
    jge     .L2_sum_done
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rsi, %rax
    movsd   (%r13,%rax,8), %xmm1    # A[j][i] (transposed)
    movq    -48(%rbp), %r10         # y pointer
    mulsd   (%r10,%rcx,8), %xmm1     # A[j][i] * y[j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L2_inner
.L2_sum_done:
    movsd   -16(%rbp), %xmm1        # beta
    mulsd   %xmm0, %xmm1             # beta * sum
    movq    -56(%rbp), %r10         # z pointer
    addsd   (%r10,%rsi,8), %xmm1     # + z[i]
    movq    -40(%rbp), %r10         # x pointer
    movsd   %xmm1, (%r10,%rsi,8)     # x[i] = result
    incq    %rsi
    jmp     .L2_outer
.L2_done:

    # Step 3: w += alpha * A * x_updated
    xorq    %rsi, %rsi          # i = 0
.L3_outer:
    cmpq    %r12, %rsi
    jge     .L3_done
    xorpd   %xmm0, %xmm0        # sum = 0.0
    xorq    %rcx, %rcx          # j = 0
.L3_inner:
    cmpq    %r12, %rcx
    jge     .L3_sum_done
    movq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm1     # A[i][j]
    movq    -40(%rbp), %r10         # x pointer (updated)
    mulsd   (%r10,%rcx,8), %xmm1     # A[i][j] * x[j]
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .L3_inner
.L3_sum_done:
    movsd   -8(%rbp), %xmm1         # alpha
    mulsd   %xmm0, %xmm1             # alpha * sum
    movq    -32(%rbp), %r10         # w pointer
    addsd   (%r10,%rsi,8), %xmm1     # + w[i]
    movsd   %xmm1, (%r10,%rsi,8)     # w[i] = result
    incq    %rsi
    jmp     .L3_outer
.L3_done:

    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
