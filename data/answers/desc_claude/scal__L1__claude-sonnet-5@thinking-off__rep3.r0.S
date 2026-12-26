.globl scal
.text
.p2align 4
scal:
    /* n = rdi, a = xmm0, x = rsi */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = [a,a,a,a] */

    movq    %rdi, %rax
    xorq    %rcx, %rcx             /* index */

    cmpq    $4, %rax
    jl      .Ltail

    movq    %rax, %rdx
    andq    $-4, %rdx              /* number of elements processed in main loop */

.Lmain_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    addq    $4, %rcx
    cmpq    %rdx, %rcx
    jl      .Lmain_loop

.Ltail:
    cmpq    %rax, %rcx
    jge     .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret
