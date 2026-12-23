    .file   "gemver.S"
    .globl  gemver
    .type   gemver, @function

    .text
    .p2align 4

gemver:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    subq    $0x80, %rsp
    movdqa  %xmm6,  -0x08(%rsp)
    movdqa  %xmm7,  -0x10(%rsp)
    movdqa  %xmm8,  -0x18(%rsp)
    movdqa  %xmm9,  -0x20(%rsp)
    movdqa  %xmm10, -0x28(%rsp)
    movdqa  %xmm11, -0x30(%rsp)
    movdqa  %xmm12, -0x38(%rsp)
    movdqa  %xmm13, -0x40(%rsp)
    movdqa  %xmm14, -0x48(%rsp)
    movdqa  %xmm15, -0x50(%rsp)

    # Save arguments
    # n is at -0x58, alpha at -0x60, beta at -0x68, A at -0x70, u1 at -0x78, v1 at -0x80, u2 at -0x88, v2 at -0x90
    # w at -0xA0, x at -0xA8, y at -0xB0, z at -0xB8
    movq    %rdi, -0x58(%rsp)
    movsd   %rsi, -0x60(%rsp)
    movsd   %rdx, -0x68(%rsp)
    movq    %rcx, -0x70(%rsp)
    movq    %r8,  -0x78(%rsp)
    movq    %r9,  -0x80(%rsp)
    movq    %r10, -0x88(%rsp)
    movq    %r11, -0x90(%rsp)
    # The 8 stack args: original rsp had w,x,y,z at offsets 0,8,16,24
    # After pushing 10 regs (80 bytes) and subq 0x80 (128 bytes), total offset = 208 = 0xD0
    movq    0xD0(%rsp), -0xA0(%rsp)
    movq    0xD8(%rsp), -0xA8(%rsp)
    movq    0xE0(%rsp), -0xB0(%rsp)
    movq    0xE8(%rsp), -0xB8(%rsp)

    # Load n
    movq    -0x58(%rsp), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    -0x70(%rsp), %rcx
    movq    -0x78(%rsp), %r8
    movq    -0x80(%rsp), %r9
    movq    -0x88(%rsp), %r10
    movq    -0x90(%rsp), %r11
    movq    %rdi, %r12
    xorq    %r13, %r13

.Lp1_outer:
    movsd   (%r8,%r13,8), %xmm6
    movsd   (%r10,%r13,8), %xmm7
    xorq    %r14, %r14

.Lp1_inner:
    movsd   (%r9,%r14,8), %xmm0
    movsd   (%r11,%r14,8), %xmm1
    movsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm7, %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movq    %r13, %rax
    imulq   %rdi, %rax
    addq    %r14, %rax
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp1_inner

    incq    %r13
    cmpq    %r12, %r13
    jb      .Lp1_outer

    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    movq    -0x70(%rsp), %rcx
    movq    -0xB0(%rsp), %r8
    movq    -0xA8(%rsp), %r9
    movsd   -0x68(%rsp), %xmm15
    movq    %rdi, %r10
    movq    %rdi, %r12
    xorq    %r13, %r13

.Lp2_outer:
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14

.Lp2_inner:
    movq    %r14, %rax
    imulq   %rdi, %rax
    addq    %r13, %rax
    movsd   (%rcx,%rax,8), %xmm1
    movsd   (%r8,%r14,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp2_inner

    mulsd   %xmm15, %xmm0
    movsd   (%r9,%r13,8), %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r9,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lp2_outer

    # Phase 3: x[i] += z[i]
    movq    -0xA8(%rsp), %r8
    movq    -0xB8(%rsp), %r9
    movq    %rdi, %r10
    movq    %rdi, %r12
    xorq    %r13, %r13

.Lp3_loop:
    movsd   (%r9,%r13,8), %xmm0
    movsd   (%r8,%r13,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lp3_loop

    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    movq    -0x70(%rsp), %rcx
    movq    -0xA8(%rsp), %r8
    movq    -0xA0(%rsp), %r9
    movsd   -0x60(%rsp), %xmm15
    movq    %rdi, %r12
    xorq    %r13, %r13

.Lp4_outer:
    xorpd   %xmm0, %xmm0
    xorq    %r14, %r14

.Lp4_inner:
    movq    %r13, %rax
    imulq   %rdi, %rax
    addq    %r14, %rax
    movsd   (%rcx,%rax,8), %xmm1
    movsd   (%r8,%r14,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lp4_inner

    mulsd   %xmm15, %xmm0
    movsd   (%r9,%r13,8), %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r9,%r13,8)
    incq    %r13
    cmpq    %r12, %r13
    jb      .Lp4_outer

.Ldone:
    movdqa  -0x08(%rsp), %xmm6
    movdqa  -0x10(%rsp), %xmm7
    movdqa  -0x18(%rsp), %xmm8
    movdqa  -0x20(%rsp), %xmm9
    movdqa  -0x28(%rsp), %xmm10
    movdqa  -0x30(%rsp), %xmm11
    movdqa  -0x38(%rsp), %xmm12
    movdqa  -0x40(%rsp), %xmm13
    movdqa  -0x48(%rsp), %xmm14
    movdqa  -0x50(%rsp), %xmm15
    addq    $0x80, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
