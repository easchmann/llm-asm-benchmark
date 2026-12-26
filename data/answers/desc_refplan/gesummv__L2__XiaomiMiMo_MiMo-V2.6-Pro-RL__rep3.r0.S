/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * computes: y = alpha * A * x + beta * B * x
 *   A, B : n x n matrices, row-major (element (i,j) at i*n + j)
 *   tmp  : scratch vector of length n (tmp[i] = (A*x)[i])
 *
 * System V AMD64 ABI:
 *   n = rdi, alpha = xmm0, beta = xmm1,
 *   A = rsi, B = rdx, tmp = rcx, x = r8, y = r9
 *
 * Registers used:
 *   rsi / rdx : running pointers to row i of A and B (advance by 8*n)
 *   r10       : row index i
 *   r11       : column index j
 *   rax       : n & -4   (number of columns handled by the vector loop)
 *   ymm2      : partial sums for A (row i), ymm3: partial sums for B (row i)
 *   ymm4/ymm5 : temporaries
 *   xmm0/xmm1 : kept unchanged (alpha, beta)
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax              /* rax = n & -4 */
        xorl    %r10d, %r10d           /* i = 0 */

.Lrow:                                  /* for i = 0 .. n-1 */
        cmpq    %rdi, %r10
        jge     .Ldone

        vpxor   %ymm2, %ymm2, %ymm2    /* sumA = 0 */
        vpxor   %ymm3, %ymm3, %ymm3    /* sumB = 0 */

        xorl    %r11d, %r11d           /* j = 0 */

.Lvec:                                  /* vector part: j += 4 */
        cmpq    %rax, %r11
        jge     .Lveclim
        vmovupd (%r8, %r11, 8), %ymm4  /* x[j..j+3] */
        vmovupd (%rsi, %r11, 8), %ymm5 /* A[i][j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx, %r11, 8), %ymm5 /* B[i][j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        jmp     .Lvec

.Lveclim:
        /* horizontal reduce ymm2 -> xmm2[0], ymm3 -> xmm3[0] */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vpermilpd $1, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vpermilpd $1, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

.Lsca:                                  /* scalar tail: j = (n&-4) .. n-1 */
        cmpq    %rdi, %r11
        jge     .Lscend
        vmovsd  (%r8, %r11, 8), %xmm4  /* x[j] */
        vmovsd  (%rsi, %r11, 8), %xmm5 /* A[i][j] */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2
        vmovsd  (%rdx, %r11, 8), %xmm5 /* B[i][j] */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        incq    %r11
        jmp     .Lsca

.Lscend:
        vmovsd  %xmm2, (%rcx, %r10, 8) /* tmp[i] = sumA */
        vmulsd  %xmm2, %xmm0, %xmm4    /* alpha * sumA */
        vmulsd  %xmm3, %xmm1, %xmm5    /* beta  * sumB */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9, %r10, 8)  /* y[i] */

        leaq    (%rsi, %rdi, 8), %rsi  /* next row of A */
        leaq    (%rdx, %rdi, 8), %rdx  /* next row of B */
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
