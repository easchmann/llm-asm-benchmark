/* axpy(long n, double a, const double *x, double *y)
 *  y[i] = a * x[i] + y[i]   for i = 0 .. n-1
 *
 * System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx.
 * 256-bit AVX, 4 doubles per vector; only unaligned (8-byte) accesses used.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        /* broadcast a into ymm0: ymm0 = [a a a a].
           xmm0 lane 0 is left holding a for the scalar tail loop. */
        vmovddup        %xmm0, %xmm0                 /* xmm0 = [a a]      */
        vinsertf128     $1, %xmm0, %ymm0, %ymm0      /* ymm0 = [a a a a]  */

        movq    %rdi, %rax
        andq    $-4, %rax            /* rax = n & ~3  -> end of vector part */
        xorl    %ecx, %ecx           /* i = 0 */

        /* ---- vector loop: 4 doubles per iteration ---- */
        testq   %rax, %rax           /* test the bound before the 1st pass   */
        je      .Lscalar             /* n = 1..3 -> skip the vector loop     */
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1         /* ymm1  = x[i..i+3]           */
        vmulpd  %ymm0, %ymm1, %ymm1          /* ymm1 *= a                   */
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  /* ymm1 += y[i..i+3]           */
        vmovupd %ymm1, (%rdx,%rcx,8)         /* y[i..i+3] = ymm1            */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

        /* ---- scalar loop: the remaining n & 3 elements ---- */
.Lscalar:
        cmpq    %rdi, %rcx           /* test the bound before the 1st pass   */
        jae     .Ldone
.Lscalar_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rcx,8)
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
