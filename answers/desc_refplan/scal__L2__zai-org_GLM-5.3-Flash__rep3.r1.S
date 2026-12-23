# void scal(long n, double a, double *x)
# x = a * x, in place.
# System V AMD64: n in rdi, a in xmm0, x in rsi.

    .text
    .globl scal
    .p2align 4
scal:
    movq    %rdi, %rax          # rax = n
    andq    $-4, %rax           # rax = n & -4 (element count for vector part)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = a broadcast to all four lanes (AVX2)
    xorl    %ecx, %ecx          # i = 0

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Ltail
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec_loop

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .type   scal, @function
    .size   scal, .-scal
