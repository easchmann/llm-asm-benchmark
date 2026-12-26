    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %rsi, %r14
    movq    %rdi, %r15

    testq   %r15, %r15
    jle     .Lend
    cmpq    $3, %r14
    jl      .Lend

    leaq    -2(%r14), %rax
    movq    %rax, -48(%rbp)

.Ltloop:
    movq    %r12, %rdx
    movq    %r13, %rcx
    call    .Lkernel_v5b8
    movq    %r13, %rdx
    movq    %r12, %rcx
    call    .Lkernel_v5b8

    decq    %r15
    jg      .Ltloop

.Lend:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lkernel_v5b8:
    movq    %rsp, %rax
    andq    $-32, %rsp
    subq    $32, %rsp

    movq    %r14, -64(%rbp)
    movq    %r14, -56(%rbp)

    vpcmpeqd %ymm13, %ymm13, %ymm13
    vpsllq  $53, %ymm13, %ymm13
    vpsrlq  $2, %ymm13, %ymm13

    vpcmpeqd %ymm1, %ymm1, %ymm1
    vpsllq  $54, %ymm1, %ymm1
    vpsrlq  $2, %ymm1, %ymm1

    movq    %r14, %r8
    salq    $3, %r8
    salq    $2, %r8
    vmovapd %ymm1, (%rsp)
    vmovapd %ymm13, 32(%rsp)

    movq    -48(%rbp), %r9
    movq    %r9, %rbx
    addq    $-32, %rbx
    cmpq    $0, %rbx
    jle     .L1s_sa
    movq    $32, %r10
    jmp     .L2s
.L1s_sa:
    movq    $1, %r10
.L2s:
    movq    %r10, %r9
    movq    %r14, %r11
    decq    %r11
    jmp     .L9s
.L10s:
    addq    %r11, %r11
    leaq    (%r10,%r11), %rsi
.L9s:
    cmpq    %rsi, %r11
    jg      .L5s
    movq    %rsi, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    leaq    (%rax,%rdx,1), %r8
    leaq    (%r8,%r14,8), %rdi
    leaq    (%rdi,%r14,8), %rax
    movq    %r9, %r11
    jmp     .L11s
.L12s:
    addq    %r11, %r11
    leaq    (%r9,%r11), %rsi
.L11s:
    cmpq    %rsi, %r11
    jg      .L10s

    testq   %rbx, %rbx
    jle     .L1s_sb
    movq    $32, %rsi
    jmp     .L2s_sb
.L1s_sb:
    movq    $1, %rsi
.L2s_sb:
    subq    %rsi, %r11

    movq    %rsi, -24(%rbp)
    movq    %r8, -16(%rbp)
    movq    %rdi, -8(%rbp)
    leaq    (%rsi,%rsi,1), %r8
    movq    %r8, -40(%rbp)
    movq    %r8, -32(%rbp)
    movq    %rcx, -80(%rbp)
    movq    %rsi, %r8
    jmp     .L4s_sb

.L3s_sb:
    cmpq    $32, %r8
    je      .L50s
.L4s_sb:
    cmpq    %rsi, %r8
    jle     .L5s_sb
    movl    $32, %r9d
    jmp     .L6s_sb
.L5s_sb:
    movl    %r8d, %r9d
.L6s_sb:
    movslq  %r9d, %r9
    subq    %r9, %r8
    movq    %r8, %rbx
    addq    $32, %rbx

    testq   %rbx, %rbx
    jle     .L7s_sb
    addq    %r9, %r11
    vmovupd 32(%rsp), %ymm10
    movq    %r11, %r8
    salq    $3, %r8
    vmovupd %ymm10, 32(%rsp)

    movq    -80(%rbp), %rcx
    vmovupd 32(%rsp), %ymm10
    leaq    (%rcx,%r11,8), %rsi
    movq    %rsi, %r9
    shrq    $5, %r9
    cmpq    $0, %r9
    je      .L8s_sb
    movq    $32, %rsi
    jmp     .L3s_sb
.L8s_sb:

    movq    $1, %rsi
    jmp     .L3s_sb

.L50s:
    vmovupd (%rsp), %ymm13
    vmovupd 32(%rsp), %ymm14
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vpsllq  $52, %ymm7, %ymm7
    vpsrlq  $2, %ymm7, %ymm7
    vaddpd  %ymm14, %ymm14, %ymm9
    vaddpd  %ymm9, %ymm7, %ymm7
    vaddpd  %ymm9, %ymm14, %ymm7
    vaddpd  %ymm9, %ymm9, %ymm7

    vaddpd  %ymm13, %ymm13, %ymm10
    vaddpd  %ymm10, %ymm13, %ymm10
    vaddpd  %ymm10, %ymm13, %ymm10

    vaddpd  %ymm7, %ymm9, %ymm10

    vpcmpeqd %ymm1, %ymm1, %ymm1
    vpsllq  $54, %ymm1, %ymm1
    vpsrlq  $2, %ymm1, %ymm1

    movq    $1, %r11
    movq    -48(%rbp), %rdi
    jmp     .L4s

.L3s:
    incq    %r11
.L4s:
    cmpq    %rdi, %r11
    jg      .Lend_k

    testq   %rbx, %rbx
    jle     .L5s
    movl    $32, %r9d
    jmp     .L6s
.L5s:
    movl    %r8d, %r9d
.L6s:
    movslq  %r9d, %r9
    subq    %r9, %r8
    movq    %r8, %rbx
    addq    $32, %rbx

    testq   %rbx, %rbx
    jle     .L7s
    addq    %r9, %r11
    vmovupd 32(%rsp), %ymm10

    movq    %r11, %r8
    salq    $3, %r8
    vmovupd %ymm10, 32(%rsp)
    leaq    (%rcx,%r11,8), %rsi

    movq    %rsi, %r9
    shrq    $5, %r9
    cmpq    $0, %r9
    je      .L8s
    movq    $32, %rsi
    jmp     .L3s
.L8s:

    movq    $1, %rsi
    jmp     .L3s

.Lend_k:
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack, "", @progbits
