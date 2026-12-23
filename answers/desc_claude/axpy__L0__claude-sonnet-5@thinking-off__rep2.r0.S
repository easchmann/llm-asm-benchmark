/* axpy: void axpy(long n, double a, const double *x, double *y)
 *
 * Arguments (SysV AMD64 ABI):
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 *
 * y[i] = a * x[i] + y[i]
 */

    .text
    .globl axpy
    .type axpy, @function
axpy:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Broadcast a into ymm1 (and xmm1 for scalar tail) */
    vmovddup %xmm0, %xmm1          /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   /* ymm1 = [a,a,a,a] */

    movq    %rdi, %rcx
    xorq    %rax, %rax             /* rax = index i */

    /* Process 16 doubles per iteration (4 x ymm of 4 doubles) */
    movq    %rcx, %r8
    andq    $-16, %r8              /* r8 = n rounded down to multiple of 16 */
    cmpq    $16, %rcx
    jb      .Ltail_setup

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmovupd 96(%rsi,%rax,8), %ymm5

    vmovupd (%rdx,%rax,8), %ymm6
    vmovupd 32(%rdx,%rax,8), %ymm7
    vmovupd 64(%rdx,%rax,8), %ymm8
    vmovupd 96(%rdx,%rax,8), %ymm9

    vfmadd231pd %ymm1, %ymm2, %ymm6
    vfmadd231pd %ymm1, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm8
    vfmadd231pd %ymm1, %ymm5, %ymm9

    vmovupd %ymm6, (%rdx,%rax,8)
    vmovupd %ymm7, 32(%rdx,%rax,8)
    vmovupd %ymm8, 64(%rdx,%rax,8)
    vmovupd %ymm9, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lloop16

.Ltail_setup:
    /* Process remaining in chunks of 4 using ymm */
    movq    %rcx, %r9
    subq    %rax, %r9              /* remaining count */
    cmpq    $4, %r9
    jb      .Lscalar_tail

    movq    %rcx, %r8
    subq    %rax, %r8
    andq    $-4, %r8
    addq    %rax, %r8              /* r8 = last index aligned to 4 from rax */

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm6
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vmovupd %ymm6, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lloop4

.Lscalar_tail:
    cmpq    %rcx, %rax
    jge     .Ldone

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm2
    vmovsd  (%rdx,%rax,8), %xmm6
    vfmadd231sd %xmm1, %xmm2, %xmm6
    vmovsd  %xmm6, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
