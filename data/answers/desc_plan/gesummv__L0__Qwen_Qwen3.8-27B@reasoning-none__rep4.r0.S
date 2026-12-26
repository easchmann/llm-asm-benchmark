    .text
    .globl gesummv
    .p2align 4
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    8(%rbp), %r15
    movsd   %xmm0, %xmm4
    movsd   %xmm1, %xmm5

    movq    %rdi, %rbx
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %r8, %rdx
    movq    %r9, %r14

    testq   %rbx, %rbx
    je      .Lend

    movq    $0, %rcx

.Louter:
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (, %rax, 8), %r8
    leaq    (%r12, %r8), %r10
    leaq    (%r13, %r8), %r11
    leaq    (%rdx, %rcx, 8), %r9
    leaq    (%r15, %rcx, 8), %rsi

    vxorpd  %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1

    movq    $0, %rax
    movq    %rbx, %rdx
    sarq    $2, %rdx

.Lvec_loop:
    testq   %rdx, %rdx
    je      .Lvec_done
    leaq    (, %rax, 32), %r8
    vmovupd (%r10, %r8), %ymm2
    vmovupd (%r11, %r8), %ymm3
    vmovupd (%r14, %r8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    incq    %rax
    decq    %rdx
    jmp     .Lvec_loop

.Lvec_done:
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm2, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, %xmm6

    vextractf128 $0, %ymm1, %xmm2
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm2, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, %xmm7

    movq    %rbx, %rax
    andq    $-4, %rax
    movq    %rax, %rcx

.Ltail:
    cmpq    %rbx, %rcx
    je      .Ltail_done
    leaq    (%r10, %rcx, 8), %r8
    leaq    (%r11, %rcx, 8), %rax
    leaq    (%r14, %rcx, 8), %r10
    vmulsd  (%r10), %xmm0, %xmm0
    vmulsd  (%r8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm6, %xmm6
    vmulsd  (%rax), %xmm0, %xmm0
    vmulsd  (%r10), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    incq    %rcx
    jmp     .Ltail

.Ltail_done:
    vmovsd  %xmm6, (%r9)       # tmp[i] = t_acc
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)      # y[i] = alpha*t_acc + beta*y_acc

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
