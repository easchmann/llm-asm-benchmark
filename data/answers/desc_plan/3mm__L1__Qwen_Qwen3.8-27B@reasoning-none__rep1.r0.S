.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $40, %rsp

    movq    %rdi,  (%rsp)
    movq    %rsi,  8(%rsp)
    movq    %rdx,  16(%rsp)
    movq    %rcx,  24(%rsp)
    movq    %r8,   32(%rsp)
    movq    %r9,    %rbx
    movq    56(%rsp), %r12
    movq    64(%rsp), %r13
    movq    72(%rsp), %r14
    movq    80(%rsp), %r15
    movq    88(%rsp), %rbp

    /* Phase 1: E = A * B */
    movq    16(%rsp), %rax
    salq    $3, %rax
    movq    %rax, %r8
    movq    8(%rsp), %rax
    salq    $3, %rax
    movq    %rax, %rcx
    movq    8(%rsp), %rax
    andq    $-4, %rax
    movq    %rax, %r15
    movq    8(%rsp), %rax
    shrq    $2, %rax
    movq    %rax, %r13

    movq    $0, %rax

.Lp1_i:
    cmpq    (%rsp), %rax
    jge     .Lp1_done

    leaq    (%r12,%rax,%r8), %r12
    leaq    (%rbx,%rax,%rcx), %r14

    movq    $0, %rbx

.Lp1_jv:
    cmpq    %r13, %rbx
    jge     .Lp1_tail

    leaq    (%rbx,%rbx), %rax
    salq    $4, %rax
    vpxor   %ymm0, %ymm0, %ymm0
    movq    $0, %rdx

.Lp1_k:
    cmpq    16(%rsp), %rdx
    jge     .Lp1_store

    leaq    (%r12,%rdx,8), %r12
    vbroadcastsd (%r12), %ymm1
    movq    8(%rsp), %rax
    imulq   %rdx, %rax
    leaq    (%rbx,%rbx), %r12
    salq    $1, %r12
    addq    %r12, %rax
    salq    $3, %rax
    movq    64(%rsp), %r12
    addq    %rax, %r12
    vmovupd %ymm2, (%r12)
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $1, %rdx
    jmp     .Lp1_k

.Lp1_store:
    leaq    (%r14,%rax), %r12
    vmovupd %ymm0, (%r12)
    addq    $1, %rbx
    jmp     .Lp1_jv

.Lp1_tail:
    movq    %r15, %rbx
    movq    8(%rsp), %r13
    cmpq    %r13, %rbx
    jge     .Lp1_ni

.Lp1_tj:
    cmpq    %r13, %rbx
    jge     .Lp1_ni
    vpxor   %xmm0, %xmm0, %xmm0
    movq    $0, %rax

.Lp1_tk:
    cmpq    16(%rsp), %rax
    jge     .Lp1_ts
    addq    $1, %rax
    jmp     .Lp1_tk

.Lp1_ts:
    addq    $1, %rbx
    jmp     .Lp1_tj

.Lp1_ni:
    jmp     .Lp1_done

.Lp1_done:
    vzeroupper
    addq    $40, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
.size mm3, .-mm3
