.globl scal
.type scal, @function
scal:
    vbroadcastsd %xmm0, %ymm1
    xorq    %rcx, %rcx
    movq    %rdi, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    je      .Ltail

.Lloop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jne     .Lloop

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone

.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar

.Ldone:
    vzeroupper
    ret
