# scal(long n, double a, double *x):  x[i] *= a for all i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Uses AVX (256-bit, 4 doubles per iteration) plus a scalar tail.

    .text
    .p2align 4
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast the scalar a into all four lanes of ymm0.
    # (Low lane still equals a, usable by scalar VEX mulsd on xmm0.)
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4 : number of elements covered by the vector part.
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = i (element index)
    xorl    %ecx, %ecx

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar_loop
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec_loop

.Lscalar_loop:
    cmpq    %rcx, %rdi          # n > i ?
    jbe     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rcx, %rdi
    ja      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.Lend:
    .size   scal, .Lend - scal
