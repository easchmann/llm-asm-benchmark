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

    # Long-lived values:
    #   rbx  = n
    #   r12  = A
    #   r15  = row stride in bytes (8*n)
    #   r10  = n & ~3, the vectorized element bound
    #   ymm15 = alpha broadcast
    #   ymm14 = beta broadcast
    movq    %rdi, %rbx
    movq    %rsi, %r12
    leaq    0(,%rdi,8), %r15
    movq    %rbx, %r10
    andq    $-4, %r10
    vbroadcastsd %xmm0, %ymm15
    vbroadcastsd %xmm1, %ymm14

    # ------------------------------------------------------------------
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    movq    %rdx, %r13              # u1
    movq    %r8, %r14               # u2
    movq    %r12, %rsi              # current A row
    xorl    %edx, %edx              # i = 0

.L_a_row:
    vbroadcastsd (%r13,%rdx,8), %ymm12
    vbroadcastsd (%r14,%rdx,8), %ymm13
    xorl    %eax, %eax              # j = 0

.L_a_vec_test:
    cmpq    %r10, %rax
    jae     .L_a_tail_test

    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd (%rcx,%rax,8), %ymm1
    vmulpd  %ymm12, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  %ymm13, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .L_a_vec_test

.L_a_tail_test:
    cmpq    %rbx, %rax
    jae     .L_a_row_next

    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  (%rcx,%rax,8), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)

    incq    %rax
    jmp     .L_a_tail_test

.L_a_row_next:
    addq    %r15, %rsi
    incq    %rdx
    cmpq    %rbx, %rdx
    jb      .L_a_row

    # ------------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    # Vectorize over four independent output columns.
    # ------------------------------------------------------------------
    movq    24(%rbp), %rdi          # x
    movq    32(%rbp), %r13          # y
    xorl    %r8d, %r8d              # i = 0

.L_x_vec_test:
    cmpq    %r10, %r8
    jae     .L_x_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0     # four column sums
    leaq    (%r12,%r8,8), %rsi      # &A[0][i]
    xorl    %ecx, %ecx              # j = 0

.L_x_vec_rows:
    vmovupd (%rsi), %ymm1
    vbroadcastsd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r15, %rsi
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .L_x_vec_rows

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd (%rdi,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%r8,8)

    addq    $4, %r8
    jmp     .L_x_vec_test

.L_x_scalar_test:
    cmpq    %rbx, %r8
    jae     .L_z_init

    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r12,%r8,8), %rsi      # &A[0][i]
    xorl    %ecx, %ecx              # j = 0

.L_x_scalar_rows:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r15, %rsi
    incq    %rcx
    cmpq    %rbx, %rcx
    jb      .L_x_scalar_rows

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%rdi,%r8,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%r8,8)

    incq    %r8
    jmp     .L_x_scalar_test

    # ------------------------------------------------------------------
    # Phase 3: x[i] += z[i]
    # ------------------------------------------------------------------
.L_z_init:
    movq    40(%rbp), %r13          # z
    xorl    %eax, %eax              # i = 0

.L_z_vec_test:
    cmpq    %r10, %rax
    jae     .L_z_scalar_test

    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .L_z_vec_test

.L_z_scalar_test:
    cmpq    %rbx, %rax
    jae     .L_w_init

    vmovsd  (%rdi,%rax,8), %xmm0
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)

    incq    %rax
    jmp     .L_z_scalar_test

    # ------------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ------------------------------------------------------------------
.L_w_init:
    movq    16(%rbp), %r14          # w
    movq    %r12, %rsi              # current A row
    xorl    %edx, %edx              # i = 0

.L_w_row:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector dot-product accumulator
    xorl    %eax, %eax              # j = 0

.L_w_vec_test:
    cmpq    %r10, %rax
    jae     .L_w_reduce

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .L_w_vec_test

.L_w_reduce:
    # Reduce four lanes to a scalar in xmm0.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L_w_scalar_test:
    cmpq    %rbx, %rax
    jae     .L_w_finish

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .L_w_scalar_test

.L_w_finish:
    vmovsd  (%r14,%rdx,8), %xmm1
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%r14,%rdx,8)

    addq    %r15, %rsi
    incq    %rdx
    cmpq    %rbx, %rdx
    jb      .L_w_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
