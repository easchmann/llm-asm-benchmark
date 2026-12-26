# void scal(long n, double a, double *x)
# n: rdi, a: xmm0, x: rsi
.globl scal
.type scal,@function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a to 4 doubles

    movq    %rdi, %rcx
    movq    %rsi, %rax             # x pointer

    cmpq    $4, %rcx
    jl      .Ltail

    movq    %rcx, %rdx
    andq    $-4, %rdx               # rdx = n rounded down to multiple of 4
    xorq    %r8, %r8

.Lvec_loop:
    vmovupd (%rax,%r8,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%r8,8)
    addq    $4, %r8
    cmpq    %rdx, %r8
    jl      .Lvec_loop

    cmpq    %rdx, %rcx
    je      .Ldone_vzero

    movq    %r8, %r9                # remaining start index

.Ltail_loop:
    vmovsd  (%rax,%r9,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%r9,8)
    incq    %r9
    cmpq    %rcx, %r9
    jl      .Ltail_loop

.Ldone_vzero:
    vzeroupper
    ret

.Ltail:
    xorq    %r9, %r9
.Ltail_loop2:
    vmovsd  (%rax,%r9,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax,%r9,8)
    incq    %r9
    cmpq    %rcx, %r9
    jl      .Ltail_loop2

.Ldone:
    ret
