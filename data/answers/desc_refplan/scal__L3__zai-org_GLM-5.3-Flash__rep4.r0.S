# void scal(long n, double a, double *x)
# Multiply each element of x[0..n-1] by a, in place.
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi.

    .text
    .globl scal
    .type scal, @function
scal:
    # rax = n & -4   (number of elements handled by the vector loop)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = element index i
    xorl    %ecx, %ecx

    # Broadcast a to all four lanes of ymm0 (low lane still holds a).
    vbroadcastsd %xmm0, %ymm0

.Lvector_loop:
    cmpq    %rax, %rcx          # while (i < n & -4)
    jae     .Lscalar_start
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_start:
.Lscalar_loop:
    cmpq    %rdi, %rcx          # while (i < n)
    jae     .Ldone
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
