# void scal(long n, double a, double *x)
# n -> rdi, a -> xmm0, x -> rsi
# AT&T syntax, SysV x86-64

.globl scal
.type scal,@function

scal:
    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast a into ymm1 (4 doubles) and xmm1 (1 double)
    vmovddup %xmm0, %xmm1          # xmm1 = {a, a}
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = {a,a,a,a}

    movq    %rdi, %rax
    xorq    %rcx, %rcx             # index

    # process in chunks of 4 while possible
    movq    %rax, %r8
    shrq    $2, %r8                # number of 4-wide iterations
    testq   %r8, %r8
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    decq    %r8
    jnz     .Lvec_loop

.Ltail:
    cmpq    %rax, %rcx
    jge     .Lend

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Lscalar_loop

.Lend:
    vzeroupper
.Ldone:
    ret

.size scal,.-scal
