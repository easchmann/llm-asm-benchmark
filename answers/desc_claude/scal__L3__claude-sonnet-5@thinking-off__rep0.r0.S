# void scal(long n, double a, double *x)
# n = rdi, a = xmm0, x = rsi
.globl scal
.text
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          # xmm0 = [a, a]
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # ymm0 = [a,a,a,a]

    movq    %rdi, %rcx
    andq    $3, %rcx               # remainder count for cleanup after main 4-wide loop
    movq    %rdi, %rax
    shrq    $2, %rax               # number of 4-element blocks
    xorq    %rdx, %rdx              # index into x

    testq   %rax, %rax
    jz      .Ltail

.Lmain_loop:
    vmovupd (%rsi,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rdx,8)
    addq    $4, %rdx
    decq    %rax
    jnz     .Lmain_loop

.Ltail:
    testq   %rcx, %rcx
    jz      .Lend

.Ltail_loop:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rdx,8)
    incq    %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Lend:
    vzeroupper
.Ldone:
    ret
