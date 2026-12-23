    .text
    .globl heat3d
    .type heat3d, @function
# void heat3d(long tsteps, long n, double *A, double *B)
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r8              # src = A
    movq    %rcx, %r9              # dst = B
    leaq    (,%rsi,8), %r10        # row stride bytes = n*8
    movq    %r10, %r11
    imulq   %rsi, %r11             # plane stride bytes = n*n*8
    movq    %r10, %rbx
    negq    %rbx                   # -row
    movq    %r11, %r12
    negq    %r12                   # -plane
    leaq    (%rdi,%rdi), %r13      # half-step counter = 2*tsteps
    leaq    -1(%rsi), %rbp         # n-1

    vbroadcastsd .Lc0125(%rip), %ymm15

.Lhalf:
    movq    $1, %r14               # i = 1
.Li:
    movq    $1, %r15               # j = 1
.Lj:
    # offset = ((i*n + j)*n + 1) * 8
    movq    %r14, %rdi
    imulq   %rsi, %rdi
    addq    %r15, %rdi
    imulq   %rsi, %rdi
    addq    $1, %rdi
    shlq    $3, %rdi
    leaq    (%r8,%rdi), %rax       # p (src)
    leaq    (%r9,%rdi), %rdx       # q (dst)
    leaq    -2(%rsi), %rcx         # count = n-2

.Lvec:
    cmpq    $4, %rcx
    jb      .Lscalar
    vmovupd (%rax), %ymm0                  # c
    vaddpd  %ymm0, %ymm0, %ymm1            # 2c
    # i direction
    vmovupd (%rax,%r11), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%r12), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm3
    # j direction
    vmovupd (%rax,%r10), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rax,%rbx), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    # k direction
    vmovupd 8(%rax), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  -8(%rax), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Lvec

.Lscalar:
    testq   %rcx, %rcx
    jz      .Ljnext
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%rax,%r11), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%r12), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm3
    vmovsd  (%rax,%r10), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rax,%rbx), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  8(%rax), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  -8(%rax), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar

.Ljnext:
    incq    %r15
    cmpq    %rbp, %r15
    jl      .Lj
    incq    %r14
    cmpq    %rbp, %r14
    jl      .Li

    xchgq   %r8, %r9               # swap src/dst
    decq    %r13
    jnz     .Lhalf

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
