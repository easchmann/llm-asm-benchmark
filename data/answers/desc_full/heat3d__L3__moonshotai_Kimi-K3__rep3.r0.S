    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r8           # src = A
    movq    %rcx, %r9           # dst = B
    movq    %rdi, %r10
    addq    %r10, %r10          # passes = 2 * tsteps

    movq    %rsi, %r13
    shlq    $3, %r13            # row stride in bytes = 8*n
    movq    %rsi, %r14
    imulq   %rsi, %r14          # n*n
    shlq    $3, %r14            # plane stride in bytes = 8*n*n
    movq    %rsi, %r15
    subq    $2, %r15            # interior extent n-2

    vbroadcastsd .Lc0125(%rip), %ymm14   # 0.125
    vbroadcastsd .Lc025(%rip),  %ymm15   # 0.25

.Lpass:
    movl    $1, %ebx            # i = 1
.Li:
    movl    $1, %ebp            # j = 1
.Lj:
    movq    %rbx, %rax
    imulq   %r14, %rax          # i * planebytes
    movq    %rbp, %rcx
    imulq   %r13, %rcx          # j * rowbytes
    addq    %rcx, %rax          # byte offset of (i, j, 0)

    leaq    8(%r8,%rax), %rsi   # src center, k = 1
    leaq    8(%r9,%rax), %rdi   # dst center, k = 1
    movq    %rsi, %r11
    subq    %r13, %r11          # (i, j-1, .)
    movq    %rsi, %r12
    addq    %r13, %r12          # (i, j+1, .)
    movq    %rsi, %rcx
    subq    %r14, %rcx          # (i-1, j, .)
    movq    %rsi, %rdx
    addq    %r14, %rdx          # (i+1, j, .)

    movq    %r15, %rax          # k elements to process

.Lkv:
    cmpq    $4, %rax
    jl      .Lks
    vmovupd (%rsi),   %ymm0     # center
    vmovupd -8(%rsi), %ymm1     # k-1
    vmovupd 8(%rsi),  %ymm2     # k+1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r11),   %ymm1     # j-1
    vmovupd (%r12),   %ymm3     # j+1
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd (%rcx),   %ymm4     # i-1
    vmovupd (%rdx),   %ymm5     # i+1
    vaddpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2 # S = sum of 6 neighbours
    vmulpd  %ymm14, %ymm2, %ymm2 # 0.125*S
    vmulpd  %ymm15, %ymm0, %ymm0 # 0.25*center
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %r11
    addq    $32, %r12
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %rax
    jmp     .Lkv
.Lks:
    testq   %rax, %rax
    jle     .Lrow
.Lksl:
    vmovsd  (%rsi),   %xmm0
    vmovsd  -8(%rsi), %xmm1
    vmovsd  8(%rsi),  %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r11),   %xmm1
    vmovsd  (%r12),   %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rcx),   %xmm4
    vmovsd  (%rdx),   %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r11
    addq    $8, %r12
    addq    $8, %rcx
    addq    $8, %rdx
    subq    $1, %rax
    jnz     .Lksl
.Lrow:
    addq    $1, %rbp
    cmpq    %r15, %rbp
    jle     .Lj
    addq    $1, %rbx
    cmpq    %r15, %rbx
    jle     .Li

    # swap src and dst roles for the next half step
    movq    %r8, %rax
    movq    %r9, %r8
    movq    %rax, %r9
    subq    $1, %r10
    jnz     .Lpass

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
.Lc025:
    .double 0.25
