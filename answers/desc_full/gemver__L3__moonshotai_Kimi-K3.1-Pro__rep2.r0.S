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

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    16(%rbp), %rbx          # w
    movq    24(%rbp), %r14          # x
    movq    32(%rbp), %r15          # y

    movq    %r12, %r11
    andq    $-4, %r11               # largest multiple of 4 <= n

    # A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    %r13, %rsi              # current row of A
    xorl    %edi, %edi              # i = 0

.L_A_row:
    vbroadcastsd (%rdx,%rdi,8), %ymm4
    vbroadcastsd (%r8,%rdi,8), %ymm5
    xorl    %eax, %eax              # j = 0

.L_A_vector:
    cmpq    %r11, %rax
    jae     .L_A_scalar

    vmovups (%rcx,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vmovups (%r9,%rax,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6

    vmovups (%rsi,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmovups %ymm6, (%rsi,%rax,8)

    addq    $4, %rax
    jmp     .L_A_vector

.L_A_scalar:
    cmpq    %r12, %rax
    jae     .L_A_next_row

    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%r9,%rax,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    vmovsd  (%rsi,%rax,8), %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi,%rax,8)

    incq    %rax
    jmp     .L_A_scalar

.L_A_next_row:
    incq    %rdi
    leaq    (%rsi,%r12,8), %rsi
    cmpq    %r12, %rdi
    jb      .L_A_row

    # x[j] += beta * sum_i(A[i,j] * y[i])
    # Traverse A by rows so all vector accesses are contiguous.
    movq    %r13, %rsi
    xorl    %edi, %edi

.L_x_row:
    vmovsd  (%r15,%rdi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2      # beta * y[i]
    vbroadcastsd %xmm2, %ymm3
    xorl    %eax, %eax

.L_x_vector:
    cmpq    %r11, %rax
    jae     .L_x_scalar

    vmovups (%rsi,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r14,%rax,8)

    addq    $4, %rax
    jmp     .L_x_vector

.L_x_scalar:
    cmpq    %r12, %rax
    jae     .L_x_next_row

    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)

    incq    %rax
    jmp     .L_x_scalar

.L_x_next_row:
    incq    %rdi
    leaq    (%rsi,%r12,8), %rsi
    cmpq    %r12, %rdi
    jb      .L_x_row

    # x += z
    movq    40(%rbp), %r10           # z
    xorl    %eax, %eax

.L_xz_vector:
    cmpq    %r11, %rax
    jae     .L_xz_scalar

    vmovups (%r14,%rax,8), %ymm2
    vmovups (%r10,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovups %ymm2, (%r14,%rax,8)

    addq    $4, %rax
    jmp     .L_xz_vector

.L_xz_scalar:
    cmpq    %r12, %rax
    jae     .L_w_initialize

    vmovsd  (%r14,%rax,8), %xmm2
    vmovsd  (%r10,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)

    incq    %rax
    jmp     .L_xz_scalar

    # w[i] += alpha * sum_j(A[i,j] * x[j])
.L_w_initialize:
    movq    %r13, %rsi
    xorl    %edi, %edi

.L_w_row:
    vxorpd  %ymm2, %ymm2, %ymm2      # four dot-product accumulators
    xorl    %eax, %eax

.L_w_vector:
    cmpq    %r11, %rax
    jae     .L_w_reduce

    vmovups (%rsi,%rax,8), %ymm3
    vmovups (%r14,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .L_w_vector

.L_w_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L_w_scalar:
    cmpq    %r12, %rax
    jae     .L_w_finish

    vmovsd  (%rsi,%rax,8), %xmm3
    vmulsd  (%r14,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .L_w_scalar

.L_w_finish:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rbx,%rdi,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rdi,8)

    incq    %rdi
    leaq    (%rsi,%r12,8), %rsi
    cmpq    %r12, %rdi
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
