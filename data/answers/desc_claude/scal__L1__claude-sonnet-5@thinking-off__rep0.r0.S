.globl scal
.text
.p2align 4
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* xmm0 = [a, a] */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = [a,a,a,a] */

    movq    %rdi, %rcx
    movq    %rsi, %rax             /* rax = pointer into x */

    cmpq    $4, %rcx
    jl      .Ltail

    movq    %rcx, %rdx
    shrq    $2, %rdx                /* rdx = n / 4 */
    movq    %rdx, %r8
    shlq    $2, %r8                 /* r8 = (n/4)*4 */

.Lvec_loop:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rdx
    jnz     .Lvec_loop

    movq    %r8, %r9
    subq    %r9, %rcx               /* rcx = remaining elements */
    testq   %rcx, %rcx
    jz      .Ldone

.Ltail:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
