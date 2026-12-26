/*
 * long cholesky(long n, double *A)
 * A is row-major n x n. On return, the lower triangle (i >= j) holds L.
 * The upper triangle (i < j) is never written.
 *
 * Algorithm, for each column j:
 *   s = A[j][j] - sum_{k<j} L[j][k]^2
 *   fail with j+1 unless s > 0 (a NaN also fails)
 *   L[j][j] = sqrt(s)
 *   for each row i > j:
 *     L[i][j] = (A[i][j] - sum_{k<j} L[i][k]*L[j][k]) / L[j][j]
 * result 0 on success
 *
 * Register use:
 *   rdi = n          rsi = A
 *   rdx = row stride in bytes (n*8)
 *   r8  = j          r9  = &A[j][0]
 *   r11 = i          r10 = &A[i][0]
 *   rcx = k
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        movq    %rdi, %rdx
        shlq    $3, %rdx                /* rdx = row stride in bytes */
        xorl    %r8d, %r8d              /* j = 0 */
        movq    %rsi, %r9               /* r9 = row j */

.Lj_loop:
        cmpq    %rdi, %r8
        jge     .Ldone

        /* Diagonal: s = A[j][j] - sum_{k<j} L[j][k]^2 */
        movsd   (%r9,%r8,8), %xmm0
        xorl    %ecx, %ecx
.Lk1:
        cmpq    %r8, %rcx
        jge     .Lk1_end
        movsd   (%r9,%rcx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rcx
        jmp     .Lk1
.Lk1_end:
        /* Require s > 0. If s <= 0 or s is NaN, jbe is taken. */
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jbe     .Lfail

        sqrtsd  %xmm0, %xmm0            /* d = sqrt(s) */
        movsd   %xmm0, (%r9,%r8,8)      /* L[j][j] = d */

        /* Below the diagonal: rows i = j+1 .. n-1 */
        leaq    (%r9,%rdx), %r10        /* r10 = row j+1 */
        leaq    1(%r8), %r11            /* i = j+1 */
.Li_loop:
        cmpq    %rdi, %r11
        jge     .Li_end
        movsd   (%r10,%r8,8), %xmm1     /* t = A[i][j] */
        xorl    %ecx, %ecx
.Lk2:
        cmpq    %r8, %rcx
        jge     .Lk2_end
        movsd   (%r10,%rcx,8), %xmm3
        mulsd   (%r9,%rcx,8), %xmm3
        subsd   %xmm3, %xmm1            /* t -= L[i][k]*L[j][k] */
        incq    %rcx
        jmp     .Lk2
.Lk2_end:
        divsd   %xmm0, %xmm1            /* t /= d */
        movsd   %xmm1, (%r10,%r8,8)     /* L[i][j] = t */
        addq    %rdx, %r10
        incq    %r11
        jmp     .Li_loop
.Li_end:
        addq    %rdx, %r9               /* next row j */
        incq    %r8
        jmp     .Lj_loop

.Lfail:
        leaq    1(%r8), %rax            /* result j+1 */
        ret

.Ldone:
        xorl    %eax, %eax              /* result 0 */
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
