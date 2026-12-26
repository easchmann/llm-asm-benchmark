.globl scal
.text
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  /* ymm0 = [a,a,a,a] */

    movq    %rdi, %rcx
    movq    %rsi, %rax             /* rax = x pointer */

    cmpq    $4, %rcx
    jl      .Ltail

    movq    %rcx, %rdx
    andq    $-4, %rdx              /* rdx = n rounded down to multiple of 4 */
    xorq    %r8, %r8

.Lavx_loop:
    vmovupd (%rax,%r8,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%r8,8)
    addq    $4, %r8
    cmpq    %rdx, %r8
    jl      .Lavx_loop

    movq    %r8, %r9
    jmp     .Ltail_from

.Ltail:
    xorq    %r9, %r9

.Ltail_from:
.Ltail_loop:
    cmpq    %rcx, %r9
    jge     .Ldone
    vmovsd  (%rax,%r9,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%r9,8)
    incq    %r9
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
