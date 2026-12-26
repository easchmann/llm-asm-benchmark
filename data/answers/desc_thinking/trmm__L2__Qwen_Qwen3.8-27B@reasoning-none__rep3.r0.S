    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $192, %rsp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # alpha is in %xmm0

    movq    $0, %rbx          # i = 0

.Li_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    movq    $0, %r10          # c = 0
    movq    %r13, %r11        # remaining cols = n

.Lc_loop:
    testq   %r11, %r11
    jle     .Lc_done

    movq    %r11, %r9
    cmpq    $8, %r9
    jbe     .Lset_r9
    movq    $8, %r9
.Lset_r9:

    # Load B[i, c..c+r9-1] into ymm0
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovupd (%rax), %ymm0

    # j = i+1
    leaq    1(%rbx), %r8

.Lj_loop:
    cmpq    %r12, %r8
    jge     .Lj_done

    # Load A[j,i] into xmm1
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %rbx, %rax
    addq    %r14, %rax
    vmovsd  (%rax), %xmm1

    # Broadcast to ymm1
    vinsertf128 $0, %xmm1, %xmm1, %ymm1
    vinsertf128 $1, %xmm1, %xmm1, %ymm1

    # Load B[j, c..c+r9-1] into ymm2
    movq    %r13, %rax
    imulq   %r8, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovupd (%rax), %ymm2

    vmulpd  %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0

    incq    %r8
    jmp     .Lj_loop

.Lj_done:
    # Multiply by alpha and store
    vinsertf128 $0, %xmm0, %xmm0, %ymm1
    vinsertf128 $1, %xmm0, %xmm0, %ymm1
    vmulpd  %ymm1, %ymm0

    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    addq    %r15, %rax
    vmovupd %ymm0, (%rax)

    addq    %r9, %r10
    subq    %r9, %r11

    jmp     .Lc_loop

.Lc_done:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    ret
    .size trmm, .-trmm
