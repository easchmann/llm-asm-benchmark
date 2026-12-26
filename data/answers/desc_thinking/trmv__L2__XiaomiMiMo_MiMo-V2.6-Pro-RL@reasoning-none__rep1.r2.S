    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack: ret(8) + rbp(8) + 5 pushes = 56. 56%16 = 8. Need 8 more.
    subq    $8, %rsp

    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = L
    movq    %rdx, %r10          # r10 = x
    movq    %rcx, %r11          # r11 = y

    xorq    %rax, %rax          # i = 0

.Lrow_loop:
    cmpq    %r8, %rax
    jge     .Ldone

    # row = i*n
    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i*n
    leaq    (%r9, %rbx, 8), %rsi  # rsi = &L[i][0]  (row start)

    movq    %r10, %rdx          # rdx = x pointer (walked)

    # k = i + 1
    leaq    1(%rax), %rcx       # rcx = k

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    movq    %rcx, %r12
    shrq    $3, %r12            # r12 = k/8
    testq   %r12, %r12
    jz      .Lrest4

.Lvec8:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r12
    jnz     .Lvec8

.Lrest4:
    movq    %rcx, %r12
    andq    $7, %r12            # remaining = k % 8
    testq   %r12, %r12
    jz      .Lreduce

    cmpq    $4, %r12
    jl      .Lscalar

    # 4-element block
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    subq    $4, %r12
    addq    $32, %rsi
    addq    $32, %rdx

.Lscalar:
    testq   %r12, %r12
    jz      .Lreduce

vpxor   %ymm6, %ymm6, %ymm6  # clear scalar acc (use xmm only below)

.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r12
    jnz     .Lscalar_loop

.Lreduce:
    vaddpd  %ymm0, %ymm1, %ymm0

    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm0, %xmm0

    vmovsd  %xmm0, (%r11, %rax, 8)

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
