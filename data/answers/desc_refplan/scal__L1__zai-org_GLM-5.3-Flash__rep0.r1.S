# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)

    .text
    .globl scal
scal:
    # System V: n -> %rdi, a -> %xmm0, x -> %rsi
    # rax = n & -4 : number of elements handled by the vector loop (multiple of 4)
    movq    %rdi, %rax
    andq    $-4, %rax

    # ymm0 = a broadcast to all four lanes (low lane still holds a)
    vbroadcastsd %xmm0, %ymm0

    # rcx = element index i
    xorq    %rcx, %rcx

.Lvector_loop:
    cmpq    %rax, %rcx              # while (i < n & ~3)
    jae     .Lscalar_loop
    vmovupd (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = ymm1 * a    (4 doubles)
    vmovupd %ymm1, (%rsi,%rcx,8)    # x[i..i+3] = ymm1
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmpq    %rdi, %rcx              # while (i < n)
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1    # xmm1 = x[i]
    vmulsd  %xmm0, %xmm1, %xmm1     # xmm1 = xmm1 * a
    vmovsd  %xmm1, (%rsi,%rcx,8)    # x[i] = xmm1
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
