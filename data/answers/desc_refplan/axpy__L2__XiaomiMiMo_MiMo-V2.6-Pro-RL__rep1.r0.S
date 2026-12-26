/*  void axpy(long n, double a, const double *x, double *y)
 *
 *  System V AMD64:  n = rdi, a = xmm0, x = rsi, y = rdx
 *  Clobbers: rax, rcx, ymm0, ymm1   (all caller-saved)
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast scalar a into all four lanes of ymm0
         * (lane 0 still holds a, so the scalar part can use xmm0) */
        vbroadcastsd %xmm0, %ymm0

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : end of vector part */
        xorl    %ecx, %ecx              /* i = 0 */

        testq   %rax, %rax              /* nothing to do in vector part? */
        jz      .Lscalar

        .p2align 4
.Lvector:
        vmovupd (%rsi,%rcx,8), %ymm1    /* ymm1 = x[i..i+3]   (unaligned) */
        vmulpd  %ymm0, %ymm1, %ymm1     /* ymm1 = a * x[i..i+3] */
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  /* ymm1 += y[i..i+3] */
        vmovupd %ymm1, (%rdx,%rcx,8)    /* y[i..i+3] = ymm1 */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvector

        /* rcx == n & ~3 here */
.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone                  /* n multiple of 4: no tail */
.Lscalar_loop:
        vmovsd  (%rsi,%rcx,8), %xmm1    /* xmm1 = x[i] (low lane of ymm1) */
        vmulsd  %xmm0, %xmm1, %xmm1     /* xmm1 = a * x[i] */
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1  /* xmm1 += y[i] */
        vmovsd  %xmm1, (%rdx,%rcx,8)    /* y[i] = xmm1 */
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
