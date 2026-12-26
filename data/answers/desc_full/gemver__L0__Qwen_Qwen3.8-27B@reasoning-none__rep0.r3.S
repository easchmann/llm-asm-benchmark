    .globl gemver
    .text
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    movq    %rdi, %r15
    movq    %rsi, %xmm10
    movq    %rdx, %xmm11
    movq    %rcx, %r12
    movq    %r8,  %r13
    movq    %r9,  %r14
    movq    8(%rbp), %rbx
    movq    16(%rbp), %r11
    movq    24(%rbp), %r10
    movq    32(%rbp), %r9
    movq    40(%rbp), %r8
    movq    48(%rbp), %rcx

    testq   %r15, %r15
    jle     .Lphase2

    movq    $0, %rax

.Lp1_i:
    cmpq    %r15, %rax
    jge     .Lphase2

    leaq    (%r13, %rax, 8), %rdx
    leaq    (%rbx, %rax, 8), %r11
    movsd   (%rdx), %xmm12
    movsd   (%r11), %xmm13

    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%r12, %rdx, 8), %rdx

    movq    $0, %r11

.Lp1_j:
    cmpq    %r15, %r11
    jge     .Lp1_i_done

    leaq    (%r14, %r11, 8), %rcx
    movsd   (%rcx), %xmm14
    leaq    (%rbx, %r11, 8), %rcx
    movsd   (%rcx), %xmm15
    mulsd   %xmm12, %xmm14
    mulsd   %xmm13, %xmm15
    addsd   %xmm15, %xmm14

    leaq    (%rdx, %r11, 8), %rcx
    movsd   (%rcx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, (%rcx)

    addq    $1, %r11
    jmp     .Lp1_j

.Lp1_i_done:
    addq    $1, %rax
    jmp     .Lp1_i

.Lphase2:
    movq    $0, %rax

.Lp2_i:
    cmpq    %r15, %rax
    jge     .Lphase3

    xorpd   %xmm12, %xmm12
    movq    $0, %rdx

.Lp2_j:
    cmpq    %r15, %rdx
    jge     .Lp2_i_done

    movq    %rdx, %r9
    imulq   %r15, %r9
    addq    %rax, %r9
    leaq    (%r12, %r9, 8), %r9
    leaq    (%r8, %rdx, 8), %rcx

    movsd   (%r9), %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rdx
    jmp     .Lp2_j

.Lp2_i_done:
    mulsd   %xmm11, %xmm12
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp2_i

.Lphase3:
    movq    $0, %rax

.Lp3_i:
    cmpq    %r15, %rax
    jge     .Lphase4

    leaq    (%r9, %rax, 8), %rcx
    leaq    (%rcx, 0), %r8
    movsd   (%r8), %xmm12
    leaq    (%r9, %rax, 8), %rcx
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp3_i

.Lphase4:
    movq    $0, %rax

.Lp4_i:
    cmpq    %r15, %rax
    jge     .Ldone

    xorpd   %xmm12, %xmm12
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8, 8), %r8

    movq    $0, %rdx

.Lp4_j:
    cmpq    %r15, %rdx
    jge     .Lp4_i_done

    leaq    (%r8, %rdx, 8), %rcx
    leaq    (%r9, %rdx, 8), %r11

    movsd   (%rcx), %xmm13
    movsd   (%r11), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rdx
    jmp     .Lp4_j

.Lp4_i_done:
    mulsd   %xmm10, %xmm12
    leaq    (%r10, %rax, 8), %rcx
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp4_i

.Ldone:
    addq    $56, %rsp
    popq    %rbp
    ret
    .size gemver, .-gemver
