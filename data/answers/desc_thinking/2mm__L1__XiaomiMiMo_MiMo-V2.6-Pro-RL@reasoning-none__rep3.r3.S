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
    subq    $104, %rsp

    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movsd   %xmm0, 32(%rsp)
    movsd   %xmm1, 40(%rsp)
    movq    %r8,  48(%rsp)
    movq    %r9,  56(%rsp)
    movq    160(%rsp), %rax
    movq    %rax, 64(%rsp)
    movq    168(%rsp), %rax
    movq    %rax, 72(%rsp)
    movq    176(%rsp), %rax
    movq    %rax, 80(%rsp)

    movq    0(%rsp), %r12
    movq    8(%rsp), %r13
    movq    16(%rsp), %r14
    movq    24(%rsp), %r15

    xorq    %rbx, %rbx
.L1i:
    cmpq    %r12, %rbx
    jge     .L1iEnd

    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    48(%rsp), %rax
    movq    %rax, 88(%rsp)

    movq    %rbx, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    addq    56(%rsp), %rax
    movq    %rax, 96(%rsp)

    movq    88(%rsp), %rdx
    movq    %r13, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.L1z:
    cmpq    $4, %rcx
    jb      .L1zT
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .L1z
.L1zT:
    testq   %rcx, %rcx
    jz      .L1zD
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jmp     .L1zT
.L1zD:

    xorq    %rbp, %rbp
.L1k:
    cmpq    %r14, %rbp
    jge     .L1kEnd

    movq    96(%rsp), %rax
    vbroadcastsd (%rax,%rbp,8), %ymm13

    movq    %rbp, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    64(%rsp), %rax

    movq    88(%rsp), %rdx
    movq    %rax, %rcx
    movq    %r13, %rsi
.L1j:
    cmpq    $4, %rsi
    jb      .L1jT
    vmulpd  (%rcx), %ymm13, %ymm0
    vaddpd  (%rdx), %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %rsi
    jmp     .L1j
.L1jT:
    testq   %rsi, %rsi
    jz      .L1jD
    vmulsd  (%rcx), %xmm13, %xmm0
    vaddsd  (%rdx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %rsi
    jmp     .L1jT
.L1jD:

    incq    %rbp
    jmp     .L1k
.L1kEnd:

    vbroadcastsd 32(%rsp), %ymm13
    movq    88(%rsp), %rdx
    movq    %r13, %rsi
.L1s:
    cmpq    $4, %rsi
    jb      .L1sT
    vmulpd  (%rdx), %ymm13, %ymm0
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rsi
    jmp     .L1s
.L1sT:
    testq   %rsi, %rsi
    jz      .L1sD
    vmulsd  (%rdx), %xmm13, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rsi
    jmp     .L1sT
.L1sD:

    incq    %rbx
    jmp     .L1i
.L1iEnd:

    xorq    %rbx, %rbx
.L2i:
    cmpq    %r12, %rbx
    jge     .L2iEnd

    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    48(%rsp), %rax
    movq    %rax, 88(%rsp)

    movq    %rbx, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    addq    80(%rsp), %rax
    movq    %rax, 96(%rsp)

    xorq    %rbp, %rbp
.L2j:
    cmpq    %r15, %rbp
    jge     .L2jEnd

    movq    96(%rsp), %rax
    vmovsd  40(%rsp), %xmm1
    vmulsd  (%rax,%rbp,8), %xmm1, %xmm0

    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8

    xorq    %rcx, %rcx
    movq    %r13, %rsi
.L2k:
    cmpq    $4, %rsi
    jb      .L2kT

    movq    88(%rsp), %rax
    vmovsd  (%rax,%rcx,8), %xmm2
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    addq    72(%rsp), %rax
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm5

    movq    88(%rsp), %rax
    vmovsd  8(%rax,%rcx,8), %xmm2
    leaq    1(%rcx), %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    addq    72(%rsp), %rax
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm6

    movq    88(%rsp), %rax
    vmovsd  16(%rax,%rcx,8), %xmm2
    leaq    2(%rcx), %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    addq    72(%rsp), %rax
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm7

    movq    88(%rsp), %rax
    vmovsd  24(%rax,%rcx,8), %xmm2
    leaq    3(%rcx), %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    addq    72(%rsp), %rax
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm8

    addq    $4, %rcx
    subq    $4, %rsi
    jmp     .L2k
.L2kT:
    testq   %rsi, %rsi
    jz      .L2kD
    movq    88(%rsp), %rax
    vmovsd  (%rax,%rcx,8), %xmm2
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rbp, %rax
    shlq    $3, %rax
    addq    72(%rsp), %rax
    vmovsd  (%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm5
    incq    %rcx
    decq    %rsi
    jmp     .L2kT
.L2kD:

    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    movq    96(%rsp), %rax
    vmovsd  %xmm0, (%rax,%rbp,8)

    incq    %rbp
    jmp     .L2j
.L2jEnd:

    incq    %rbx
    jmp     .L2i
.L2iEnd:

    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
