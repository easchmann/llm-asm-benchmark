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

    # Save arguments to stack
    # Layout after push and subq:
    # rsp+0x00: old rsp (not needed)
    # rsp+0x10: w (stack arg 0)
    # rsp+0x18: x (stack arg 1)
    # rsp+0x20: y (stack arg 2)
    # rsp+0x28: z (stack arg 3)
    # We'll save everything to fixed offsets below rsp+0x40
    # rsp+0x40: n
    # rsp+0x48: alpha
    # rsp+0x50: beta
    # rsp+0x58: A
    # rsp+0x60: u1
    # rsp+0x68: v1
    # rsp+0x70: u2
    # rsp+0x78: v2
    # rsp+0x80: w
    # rsp+0x88: x
    # rsp+0x90: y
    # rsp+0x98: z

    movq    %rdi, 0x40(%rsp)   # n
    movq    %rsi, 0x48(%rsp)   # alpha (as pointer, but actually double in xmm? No, alpha is double)
    # Wait, alpha is a double, passed in XMM register per System V.
    # Let me re-read the function signature:
    # void gemver(long n, double alpha, double beta, double *A, ...)
    # 
    # In System V x86-64:
    # Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, then stack
    # Floating point args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7, then stack
    #
    # The parameters in order:
    # 1. long n        -> RDI
    # 2. double alpha  -> XMM0
    # 3. double beta   -> XMM1
    # 4. double *A     -> RDX
    # 5. const double *u1 -> RCX
    # 6. const double *v1 -> R8
    # 7. const double *u2 -> R9
    # 8. const double *v2 -> R10
    # 9. double *w     -> R11
    # 10. double *x    -> stack+0
    # 11. const double *y -> stack+8
    # 12. const double *z -> stack+16
    #
    # So alpha is in XMM0, beta in XMM1. Let me fix the save.

    movsd   %xmm0, 0x48(%rsp)  # alpha
    movsd   %xmm1, 0x50(%rsp)  # beta
    movq    %rdx, 0x58(%rsp)   # A
    movq    %rcx, 0x60(%rsp)   # u1
    movq    %r8,  0x68(%rsp)   # v1
    movq    %r9,  0x70(%rsp)   # u2
    movq    %r10, 0x78(%rsp)   # v2
    movq    %r11, 0x80(%rsp)   # w
    # Stack args: w was R11, x is at original rsp+0, y at rsp+8, z at rsp+16
    # After pushing 10 regs (80 bytes) and subq 0x80, the original rsp is at current rsp+0xD0
    movq    0xD0(%rsp), 0x88(%rsp)  # x
    movq    0xD8(%rsp), 0x90(%rsp)  # y
    movq    0xE0(%rsp), 0x98(%rsp)  # z

    # Load n
    movq    0x40(%rsp), %rdi
    testq   %rdi, %rdi
    jle     .Ldone

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    0x58(%rsp), %rcx   # A
    movq    0x60(%rsp), %r8    # u1
    movq    0x68(%rsp), %r9    # v1
    movq    0x70(%rsp), %r10   # u2
    movq    0x78(%rsp), %r11   # v2
    movq    %rdi, %r12         # n
    xorq    %r13, %r13

.Lp1_outer:
    movsd   (%r8,%r13,8), %xmm6    # u1[i]
    movsd   (%r10,%r13,8), %xmm7   # u2[i]
    xorq    %r14, %r14

.Lp1_inner:
    movsd   (%r9,%r14,8), %xmm0    # v1[j]
    movsd   (%r11,%r14,8), %xmm1   # v2[j]
    movsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2           # u1[i] * v1[j]
    movsd   %xmm7, %xmm3
    mulsd   %xmm1, %xmm3           # u2[i] * v2[j]
    addsd   %xmm3, %xmm2           # sum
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
    movq    0x58(%rsp), %rcx   # A
    movq    0x90(%rsp), %r8    # y
    movq    0x88(%rsp), %r9    # x
    movsd   0x50(%rsp), %xmm15 # beta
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
    movq    0x88(%rsp), %r8    # x
    movq    0x98(%rsp), %r9    # z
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
    movq    0x58(%rsp), %rcx   # A
    movq    0x88(%rsp), %r8    # x
    movq    0x80(%rsp), %r9    # w
    movsd   0x48(%rsp), %xmm15 # alpha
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
