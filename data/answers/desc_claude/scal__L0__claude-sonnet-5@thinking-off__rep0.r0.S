.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [a,a,a,a]

    movq    %rdi, %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jl      .Ltail_scalar

    movq    %rcx, %rdx
    andq    $-4, %rdx            # rdx = n rounded down to multiple of 4

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %rdx, %rax
    jl      .Lvec_loop

.Ltail_scalar:
    cmpq    %rcx, %rax
    jge     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
