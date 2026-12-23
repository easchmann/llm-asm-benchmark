.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [a,a,a,a]

    xorq    %rax, %rax           # rax = index i
    movq    %rdi, %rcx
    andq    $-4, %rcx            # rcx = n rounded down to multiple of 4

    cmpq    %rcx, %rax
    jge     .Lscalar_rem

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .Lvec_loop

.Lscalar_rem:
    cmpq    %rdi, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
