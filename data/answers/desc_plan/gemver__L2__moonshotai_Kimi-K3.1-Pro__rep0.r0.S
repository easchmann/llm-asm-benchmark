    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve n, A, x, w, y, alpha, and beta.
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    56(%rsp), %r14
    movq    48(%rsp), %r15
    movq    64(%rsp), %rbx
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # r11 = 8*n, rsi = n rounded down to a multiple of four.
    movq    %r12, %r11
    salq    $3, %r11
    movq    %r12, %rsi
    andq    $-4, %rsi

    # Phase 1: A = A + u1*v1^T + u2*v2^T.
    movq    %r13, %rax
    xorl    %r10d, %r10d

.Lp1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm3
    vbroadcastsd (%r8,%r10,8), %ymm4
    xorl    %edi, %edi
    cmpq    %rsi, %rdi
    jae     .Lp1_tail_test

.Lp1_vec:
    vmovupd (%rax,%rdi,8), %ymm0
    vmovupd (%rcx,%rdi,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r9,%rdi,8), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rdi,8)
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jb      .Lp1_vec

.Lp1_tail_test:
    cmpq    %r12, %rdi
    jae     .Lp1_next

.Lp1_tail:
    vmovsd  (%rax,%rdi,8), %xmm0
    vmovsd  (%rcx,%rdi,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r9,%rdi,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rdi,8)
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lp1_tail

.Lp1_next:
    addq    %r11, %rax
    incq    %r10
    cmpq    %r12, %r10
    jb      .Lp1_row

    # Phase 2, row zero:
    # x = initial_x + z + beta*y[0]*A[0,:].
    movq    %r13, %rax
    movq    72(%rsp), %r9
    vmovsd  (%rbx), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm6
    xorl    %edi, %edi
    cmpq    %rsi, %rdi
    jae     .Lp2_r0_tail_test

.Lp2_r0_vec:
    vmovupd (%rax,%rdi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd (%r14,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rdi,8)
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jb      .Lp2_r0_vec

.Lp2_r0_tail_test:
    cmpq    %r12, %rdi
    jae     .Lp2_r0_done

.Lp2_r0_tail:
    vmovsd  (%rax,%rdi,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r14,%rdi,8), %xmm1
    vmovsd  (%r9,%rdi,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rdi,8)
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lp2_r0_tail

.Lp2_r0_done:
    cmpq    $1, %r12
    je      .Lphase3_begin

    # Add the contributions of rows 1 through n-1 to x.
    movq    $1, %r10
    leaq    (%r13,%r11), %rax

.Lp2_row:
    vmovsd  (%rbx,%r10,8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm6
    xorl    %edi, %edi
    cmpq    %rsi, %rdi
    jae     .Lp2_tail_test

.Lp2_vec:
    vmovupd (%rax,%rdi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd (%r14,%rdi,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rdi,8)
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jb      .Lp2_vec

.Lp2_tail_test:
    cmpq    %r12, %rdi
    jae     .Lp2_next

.Lp2_tail:
    vmovsd  (%rax,%rdi,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%r14,%rdi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rdi,8)
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lp2_tail

.Lp2_next:
    addq    %r11, %rax
    incq    %r10
    cmpq    %r12, %r10
    jb      .Lp2_row

    # Phase 3: w = w + alpha*A*x.
.Lphase3_begin:
    movq    %r13, %rax
    xorl    %r10d, %r10d

.Lp3_row:
    vxorpd  %ymm6, %ymm6, %ymm6
    xorl    %edi, %edi
    cmpq    %rsi, %rdi
    jae     .Lp3_reduce

.Lp3_vec:
    vmovupd (%rax,%rdi,8), %ymm0
    vmovupd (%r14,%rdi,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm6, %ymm6
    addq    $4, %rdi
    cmpq    %rsi, %rdi
    jb      .Lp3_vec

.Lp3_reduce:
    vextractf128 $1, %ymm6, %xmm1
    vaddpd  %xmm1, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6

    cmpq    %r12, %rdi
    jae     .Lp3_write

.Lp3_tail:
    vmovsd  (%rax,%rdi,8), %xmm0
    vmovsd  (%r14,%rdi,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    incq    %rdi
    cmpq    %r12, %rdi
    jb      .Lp3_tail

.Lp3_write:
    vmovsd  (%r15,%r10,8), %xmm0
    vmulsd  %xmm14, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r10,8)

    addq    %r11, %rax
    incq    %r10
    cmpq    %r12, %r10
    jb      .Lp3_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
