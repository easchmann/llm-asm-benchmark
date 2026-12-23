# scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n in rdi, a in xmm0, x in rsi
# Uses AVX (256-bit) for the vector part, VEX scalar for the tail.

    .text
    .globl  scal
    .type   scal, @function
scal:
    # broadcast a into all four lanes of ymm0
    # (low lane of xmm0 still holds a for the scalar tail)
    vbroadcastsd    %xmm0, %ymm0

    # rax = n & -4  (number of elements covered by the vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # rcx = element index i
    xorl    %ecx, %ecx

.Lvec_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar            # i >= rax: vector part done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec_loop

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone              # i >= n: all done
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
