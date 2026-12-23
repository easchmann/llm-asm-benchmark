# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Uses AVX (256-bit FMA-free vmulpd), 4 doubles per iteration.

    .text
    .globl scal
scal:
    # rax = n & -4  (end index of the vector part)
    movq   %rdi, %rax
    andq   $-4, %rax

    # broadcast a into all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i = 0
    xorl   %ecx, %ecx
    testq  %rax, %rax
    jz     .Lscalar

.Lvector:
    vmulpd (%rsi,%rcx,8), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq   $4, %rcx
    cmpq   %rax, %rcx
    jb     .Lvector

.Lscalar:
    # tail: elements 4*(n/4) .. n-1, up to 3 iterations
    cmpq   %rdi, %rcx
    jae    .Ldone
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    addq   $1, %rcx
    jmp    .Lscalar

.Ldone:
    vzeroupper
    ret

    #if defined(__ELF__)
    .section .note.GNU-stack,"",@progbits
    #endif
