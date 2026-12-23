    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, %r12               # n
    movsd   %xmm0, -8(%rbp)          # alpha
    movsd   %xmm1, -16(%rbp)         # beta
    movq    %rdx, %r13               # A
    movq    %rcx, %r14               # u1
    movq    %r8, %r15                # v1
    movq    %r9, %rbx                # u2

    # Load stack arguments
    movq    16(%rbp), %rax
    movq    %rax, -24(%rbp)          # v2
    movq    24(%rbp), %rax
    movq    %rax, -32(%rbp)          # w
    movq    32(%rbp), %rax
    movq    %rax, -40(%rbp)          # x
    movq    40(%rbp), %rax
    movq    %rax, -48(%rbp)          # y
    movq    48(%rbp), %rax
    movq    %rax, -56(%rbp)          # z

    # First loop: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r8d, %r8d               # i = 0
.L1_i:
    cmpq    %r12, %r8
    jge     .L1_end

    movsd   (%r14,%r8,8), %xmm0      # u1[i]
    movsd   (%rbx,%r8,8), %xmm1      # u2[i]
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    # row = A + i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r13, %rax               # row pointer

    movq    -24(%rbp), %rsi          # v2
    xorl    %ecx, %ecx               # j = 0
    movq    %r12, %rdx
    subq    $3, %rdx                 # n-4 for vector loop

.L1_j_vec:
    cmpq    %rdx, %rcx
    jg      .L1_j_tail
    vmovupd (%r15,%rcx,8), %ymm6     # v1[j]
    vmovupd (%rsi,%rcx,8), %ymm7     # v2[j]
    vmovupd (%rax,%rcx,8), %ymm10    # A[i*n+j]
    vmulpd  %ymm6, %ymm8, %ymm11     # u1[i]*v1[j]
    vmulpd  %ymm7, %ymm9, %ymm12     # u2[i]*v2[j]
    vaddpd  %ymm12, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, (%rax,%rcx,8)
    addq    $4, %rcx
    jmp     .L1_j_vec

.L1_j_tail:
    cmpq    %r12, %rcx
    jge     .L1_j_done
    movsd   (%r15,%rcx,8), %xmm6
    movsd   (%rsi,%rcx,8), %xmm7
    movsd   (%rax,%rcx,8), %xmm10
    mulsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm7
    addsd   %xmm6, %xmm7
    addsd   %xmm10, %xmm7
    movsd   %xmm7, (%rax,%rcx,8)
    incq    %rcx
    jmp     .L1_j_tail

.L1_j_done:
    incq    %r8
    jmp     .L1_i
.L1_end:

    # Second loop: x[i] += beta * A[j*n+i] * y[j]
    movq    -40(%rbp), %r14          # x
    movq    -48(%rbp), %r15          # y
    movsd   -16(%rbp), %xmm13        # beta
    xorl    %r8d, %r8d               # j = 0
.L2_j:
    cmpq    %r12, %r8
    jge     .L2_end

    movsd   (%r15,%r8,8), %xmm0      # y[j]
    mulsd   %xmm13, %xmm0            # factor = beta*y[j]
    vbroadcastsd %xmm0, %ymm10

    # row = A + j*n
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r13, %rax

    xorl    %ecx, %ecx               # i = 0
    movq    %r12, %rdx
    subq    $3, %rdx

.L2_i_vec:
    cmpq    %rdx, %rcx
    jg      .L2_i_tail
    vmovupd (%r14,%rcx,8), %ymm1     # x[i]
    vmovupd (%rax,%rcx,8), %ymm2     # A[j*n+i]
    vmulpd  %ymm2, %ymm10, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .L2_i_vec

.L2_i_tail:
    cmpq    %r12, %rcx
    jge     .L2_i_done
    movsd   (%r14,%rcx,8), %xmm1
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14,%rcx,8)
    incq    %rcx
    jmp     .L2_i_tail

.L2_i_done:
    incq    %r8
    jmp     .L2_j
.L2_end:

    # Third loop: x[i] += z[i]
    movq    -56(%rbp), %r15          # z
    xorl    %r8d, %r8d
.L3:
    cmpq    %r12, %r8
    jge     .L3_end
    movsd   (%r14,%r8,8), %xmm0
    movsd   (%r15,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%r8,8)
    incq    %r8
    jmp     .L3
.L3_end:

    # Fourth loop: w[i] += alpha * sum_j A[i*n+j] * x[j]
    movq    -32(%rbp), %r15          # w
    movsd   -8(%rbp), %xmm13         # alpha
    xorl    %r8d, %r8d               # i = 0
.L4_i:
    cmpq    %r12, %r8
    jge     .L4_end

    # row = A + i*n
    movq    %r12, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    addq    %r13, %rax

    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator
    vxorpd  %xmm7, %xmm7, %xmm7      # scalar accumulator

    xorl    %ecx, %ecx               # j = 0
    movq    %r12, %rdx
    subq    $3, %rdx

.L4_j_vec:
    cmpq    %rdx, %rcx
    jg      .L4_j_tail
    vmovupd (%rax,%rcx,8), %ymm2     # A[i][j]
    vmovupd (%r14,%rcx,8), %ymm3     # x[j]
    vmulpd  %ymm3, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .L4_j_vec

.L4_j_tail:
    cmpq    %r12, %rcx
    jge     .L4_sum_reduce
    movsd   (%rax,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm7
    incq    %rcx
    jmp     .L4_j_tail

.L4_sum_reduce:
    # reduce ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    addsd   %xmm7, %xmm0             # total sum
    mulsd   %xmm13, %xmm0            # alpha * sum
    movsd   (%r15,%r8,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%r8,8)

    incq    %r8
    jmp     .L4_i
.L4_end:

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
