.globl axpy
.text
.p2align 4
axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0          /* broadcast a into low 128 of xmm0 */
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = a,a,a,a */

    movq    %rdi, %rcx
    xorq    %rax, %rax             /* index */

    movq    %rdi, %r8
    shrq    $2, %r8                /* number of 4-element chunks */
    testq   %r8, %r8
    je      .Ltail

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1       /* x[i..i+3] */
    vmovupd (%rdx,%rax,8), %ymm2       /* y[i..i+3] */
    vfmadd213pd %ymm2, %ymm0, %ymm1    /* ymm1 = a*x + y */
    vmovupd %ymm1, (%rdx,%rax,8)
    addq    $4, %rax
    decq    %r8
    jne     .Lvec_loop

.Ltail:
    movq    %rcx, %r9
    andq    $3, %r9
    testq   %r9, %r9
    je      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vfmadd213sd %xmm2, %xmm0, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    decq    %r9
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
