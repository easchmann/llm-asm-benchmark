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
    leaq    (%rdi,%rdi), %r10      # number of sweeps = 2*tsteps
    leaq    0(,%rsi,8), %r11       # sj = n*8
    movq    %r11, %r12
    imulq   %rsi, %r12             # si = n*n*8
    movq    %r12, %rdi
    negq    %rdi                   # -si
    movq    %r11, %rax
    negq    %rax                   # -sj
    leaq    -2(%rsi), %r13         # n-2
    vbroadcastsd .LC0125(%rip), %ymm15

.Lsweep:
    movl    $1, %ebx               # i = 1
.Li:
    movl    $1, %ebp               # j = 1
.Lj:
    movq    %rbx, %rdx
    imulq   %rsi, %rdx
    addq    %rbp, %rdx
    imulq   %rsi, %rdx
    leaq    8(,%rdx,8), %rdx       # byte offset of (i,j,1)
    leaq    (%r8,%rdx), %r14
    leaq    (%r9,%rdx), %r15
    movq    %r13, %rcx             # k count = n-2
    cmpq    $4, %rcx
    jb      .Lscalar
.Lvec:
    vmovupd (%r14), %ymm0          # c
    vaddpd  %ymm0, %ymm0, %ymm1    # 2c
    vmovupd (%r14,%r12), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r14,%rdi), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd (%r14,%r11), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r14,%rax), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd 8(%r14), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%r14), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec
.Lscalar:
    testq   %rcx, %rcx
    jz      .Ljnext
.Lsloop:
    vmovsd  (%r14), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1
    vmovsd  (%r14,%r12), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14,%rdi), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vmovsd  (%r14,%r11), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r14,%rax), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  8(%r14), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%r14), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r15)
    addq    $8, %r14
    addq    $8, %r15
    decq    %rcx
    jnz     .Lsloop
.Ljnext:
    incq    %rbp
    cmpq    %r13, %rbp
    jbe     .Lj
    incq    %rbx
    cmpq    %r13, %rbx
    jbe     .Li

    xchgq   %r8, %r9               # swap src/dst
    decq    %r10
    jnz     .Lsweep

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
.LC0125:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
