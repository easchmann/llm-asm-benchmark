.text
.globl mm2
.type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r10
    movq    56(%rsp), %r11
    movq    64(%rsp), %r8
    movq    72(%rsp), %r9

    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=tmp, r10=A, r11=B, r8=C, r9=D
    # xmm0=alpha, xmm1=beta

    # tmp = alpha * (A * B)
    movq    $0, %rax
    .L1_i:
    cmpq    %r12, %rax
    jge     .L1_done
    movq    $0, %rdx
    .L1_j:
    cmpq    %r13, %rdx
    jge     .L1_ni
    xorpd   %xmm2
    movq    $0, %r14
    .L1_k:
    cmpq    %r14, %r14    # Bug! Let me fix.

    # I'll restart with correct register usage.
    # r14 = nk, so I can't use it for k.
    # Let me use r11 as a temp? No, r11=B.
    # Let me just save C to stack and use r8 for k, and keep C elsewhere.

    # I'll save C and D to stack, use r8 and r9 for loop vars.

    movq    %r8,  -8(%rsp)
    movq    %r9,  -16(%rsp)

    movq    $0, %rax
    .L1_i2:
    cmpq    %r12, %rax
    jge     .L1_done2
    movq    $0, %rdx
    .L1_j2:
    cmpq    %r13, %rdx
    jge     .L1_ni2
    xorpd   %xmm2
    movq    $0, %r8
    .L1_k2:
    cmpq    %r14, %r8
    jge     .L1_k2d
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %r8, %rcx
    movsd   (%r10, %rcx, 8), %xmm3
    movq    %r8, %rcx
    imulq   %r13, %rcx
    addq    %rdx, %rcx
    movsd   (%r11, %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r8
    jmp     .L1_k2
    .L1_k2d:
    mulsd   %xmm0, %xmm2
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rdx, %rcx
    movsd   %xmm2, (%rbx, %rcx, 8)
    incq    %rdx
    jmp     .L1_j2
    .L1_ni2:
    incq    %rax
    jmp     .L1_i2
    .L1_done2:

    movq    -8(%rsp),  %r8
    movq    -16(%rsp), %r9

    # D = beta*D + tmp*C
    movq    $0, %rax
    .L2_i:
    cmpq    %r12, %rax
    jge     .L2_done
    movq    $0, %rdx
    .L2_l:
    cmpq    %r15, %rdx
    jge     .L2_ni
    xorpd   %xmm2
    movq    $0, %r14    # Use r14 as j loop var? But r14=nk. Save/restore?
    # Let me save nk elsewhere or use a different reg.
    # I'll just use r8 for j since C is in... wait, I restored r8=C.
    # I need C pointer. Let me save it again.

    movq    %r8, -8(%rsp)
    movq    %r9, -16(%rsp)

    movq    $0, %rax
    .L2_i2:
    cmpq    %r12, %rax
    jge     .L2_done2
    movq    $0, %rdx
    .L2_l2:
    cmpq    %r15, %rdx
    jge     .L2_ni2
    xorpd   %xmm2
    movq    $0, %r8
    .L2_j2:
    cmpq    %r13, %r8
    jge     .L2_j2d
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx
    movsd   (%rbx, %rcx, 8), %xmm3
    movq    %r8, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    movsd   (-8(%rsp), %rcx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %r8
    jmp     .L2_j2
    .L2_j2d:
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    movsd   (-16(%rsp), %rcx, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (-16(%rsp), %rcx, 8)
    incq    %rdx
    jmp     .L2_l2
    .L2_ni2:
    incq    %rax
    jmp     .L2_i2
    .L2_done2:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
