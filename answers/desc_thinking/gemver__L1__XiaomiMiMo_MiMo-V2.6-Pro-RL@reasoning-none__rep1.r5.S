    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack args: w @ 56(%rsp), x @ 64(%rsp), y @ 72(%rsp), z @ 80(%rsp)

    vmovsd  %xmm0, %xmm0, %xmm15
    vmovsd  %xmm1, %xmm1, %xmm14

    # ---- Phase 1 ----
    xorl    %r14d, %r14d

.Lp1_i:
    movslq  %r14d, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r13

    vbroadcastsd (%rdx, %r14, 8), %ymm8
    vbroadcastsd (%r8,  %r14, 8), %ymm9

    xorl    %r15d, %r15d

.Lp1_j:
    movl    %edi, %eax
    subl    %r15d, %eax
    cmpl    $4, %eax
    jl      .Lp1_j_scalar

    vmovupd (%rcx, %r15, 8), %ymm10
    vmulpd  %ymm8, %ymm10, %ymm10
    vmovupd (%r9,  %r15, 8), %ymm11
    vmulpd  %ymm9, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  (%r13, %r15, 8), %ymm10, %ymm11
    vmovupd %ymm11, (%r13, %r15, 8)
    addl    $4, %r15d
    jmp     .Lp1_j

.Lp1_j_scalar:
    cmpl    %edi, %r15d
    jge     .Lp1_j_done

    vmovsd  (%rcx, %r15, 8), %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10
    vmovsd  (%r9,  %r15, 8), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  (%r13, %r15, 8), %xmm10, %xmm11
    vmovsd  %xmm11, (%r13, %r15, 8)
    incl    %r15d
    jmp     .Lp1_j_scalar

.Lp1_j_done:
    incl    %r14d
    cmpl    %edi, %r14d
    jb      .Lp1_i

    # ---- Phase 2 & 3 ----
    movq    64(%rsp), %r13
    movq    72(%rsp), %r14
    movq    80(%rsp), %r15

    xorl    %ebx, %ebx

.Lp2_i:
    movslq  %ebx, %rbp

    vxorpd  %xmm2, %xmm2, %xmm2
    xorl    %r12d, %r12d

.Lp2_j:
    cmpl    %edi, %r12d
    jge     .Lp2_j_done

    movslq  %r12d, %rax
    imulq   %rdi, %rax
    addq    %rbp, %rax
    vmovsd  (%rsi, %rax, 8), %xmm3
    vmulsd  (%r14, %r12, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incl    %r12d
    jmp     .Lp2_j

.Lp2_j_done:
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  (%r13, %rbp, 8), %xmm2, %xmm2
    vaddsd  (%r15, %rbp, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13, %rbp, 8)

    incl    %ebx
    cmpl    %edi, %ebx
    jb      .Lp2_i

    # ---- Phase 4 ----
    movq    56(%rsp), %r13
    movq    64(%rsp), %r14

    xorl    %ebx, %ebx

.Lp4_i:
    movslq  %ebx, %rbp
    imulq   %rdi, %rbp
    leaq    (%rsi, %rbp, 8), %r12

    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %r15d, %r15d

.Lp4_j:
    movl    %edi, %eax
    subl    %r15d, %eax
    cmpl    $4, %eax
    jl      .Lp4_j_reduce

    vmovupd (%r12, %r15, 8), %ymm3
    vmovupd (%r14, %r15, 8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addl    $4, %r15d
    jmp     .Lp4_j

.Lp4_j_reduce:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm5
    vmovsd  %xmm5, %xmm6
    vunpckhpd %xmm5, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

.Lp4_j_scalar:
    cmpl    %edi, %r15d
    jge     .Lp4_j_done

    vmovsd  (%r12, %r15, 8), %xmm3
    vmulsd  (%r14, %r15, 8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    incl    %r15d
    jmp     .Lp4_j_scalar

.Lp4_j_done:
    vmulsd  %xmm15, %xmm6, %xmm6
    vaddsd  (%r13, %rbp, 8), %xmm6, %xmm6
    vmovsd  %xmm6, (%r13, %rbp, 8)

    incl    %ebx
    cmpl    %edi, %ebx
    jb      .Lp4_i

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
