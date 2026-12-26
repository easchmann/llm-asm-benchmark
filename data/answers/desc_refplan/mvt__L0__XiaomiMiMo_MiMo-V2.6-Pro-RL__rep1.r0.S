/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * A is n x n, row-major.
 *
 * System V x86-64 arguments:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Registers:
 *   rax  = n & -4            (bound of the vectorised part)
 *   r10  = i  (row index)
 *   r11  = j  (column index)
 *   ymm2 = 4-lane accumulator for the row dot product
 *   ymm3 = y_2[i] broadcast to four lanes
 *   xmm6 = scalar accumulator
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & -4          */
        xorl    %r10d, %r10d            /* i = 0                 */

        .p2align 4
.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot-product accumulator */
        vbroadcastsd (%r8,%r10,8), %ymm3 /* ymm3 = y_2[i] (x4)   */
        xorl    %r11d, %r11d            /* j = 0                 */
        jmp     .Lvec_chk

        /* vectorised inner part: 4 columns at a time */
        .p2align 4
.Lvec:
        vmovupd (%r9,%r11,8),  %ymm4    /* A[i][j..j+3]          */
        vmovupd (%rcx,%r11,8), %ymm5    /* y_1[j..j+3]           */
        vmulpd  %ymm5, %ymm4, %ymm6     /* A * y_1               */
        vaddpd  %ymm6, %ymm2, %ymm2     /* acc ......... +=      */
        vmulpd  %ymm3, %ymm4, %ymm6     /* A * y_2[i]            */
        vmovupd (%rdx,%r11,8), %ymm7    /* x2[j..j+3]            */
        vaddpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx,%r11,8)    /* x2[j..j+3] += A*y_2[i]*/
        addq    $4, %r11
.Lvec_chk:
        cmpq    %rax, %r11
        jl      .Lvec

        /* horizontal reduction of ymm2 into the scalar xmm6 */
        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm2     /* [a+c , b+d]           */
        vpermilpd $1, %xmm2, %xmm5      /* [b+d , a+c]           */
        vaddsd  %xmm5, %xmm2, %xmm6     /* sum = a+b+c+d         */

        /* scalar tail: columns n&(3) .. n-1 */
        jmp     .Lsca_chk
        .p2align 4
.Lsca:
        vmovsd  (%r9,%r11,8),  %xmm4    /* A[i][j]               */
        vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   /* A * y_1[j]     */
        vaddsd  %xmm5, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm4, %xmm5     /* A * y_2[i]            */
        vaddsd  (%rdx,%r11,8), %xmm5, %xmm5   /* x2[j] + ...    */
        vmovsd  %xmm5, (%rdx,%r11,8)    /* x2[j] += A*y_2[i]     */
        addq    $1, %r11
.Lsca_chk:
        cmpq    %rdi, %r11
        jl      .Lsca

        vaddsd  (%rsi,%r10,8), %xmm6, %xmm6   /* x1[i] + sum    */
        vmovsd  %xmm6, (%rsi,%r10,8)

        leaq    (%r9,%rdi,8), %r9       /* A += 8*n (next row)   */
        incq    %r10                    /* ++i                   */
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
