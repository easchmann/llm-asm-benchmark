/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A (row-major n x n)
 *   Returns 0 on success, or j+1 if the pivot at step j is not > 0.
 *   All floating-point work is scalar and runs in the same order as
 *   the reference C code, so results match it bit for bit.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        leaq    (,%rdi,8), %r8          /* r8 = row stride in bytes */
        xorl    %ecx, %ecx              /* rcx = j */
        movq    %rsi, %r9               /* r9 = &A[j*n] */

.Lj_loop:
        cmpq    %rdi, %rcx
        jge     .Ldone

        /* d = A[j][j] - sum_{k<j} A[j][k]^2 */
        movsd   (%r9,%rcx,8), %xmm0
        xorl    %edx, %edx
.Ld_loop:
        cmpq    %rcx, %rdx
        jge     .Ld_end
        movsd   (%r9,%rdx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rdx
        jmp     .Ld_loop
.Ld_end:
        /* fail if not (d > 0.0); NaN also fails */
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jbe     .Lfail

        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r9,%rcx,8)

        /* for i = j+1 .. n-1 */
        leaq    1(%rcx), %r11           /* r11 = i */
        leaq    (%r9,%r8), %r10         /* r10 = &A[i*n] */
.Li_loop:
        cmpq    %rdi, %r11
        jge     .Li_end
        movsd   (%r10,%rcx,8), %xmm1    /* s = A[i][j] */
        xorl    %edx, %edx
.Ls_loop:
        cmpq    %rcx, %rdx
        jge     .Ls_end
        movsd   (%r10,%rdx,8), %xmm2
        mulsd   (%r9,%rdx,8), %xmm2
        subsd   %xmm2, %xmm1
        incq    %rdx
        jmp     .Ls_loop
.Ls_end:
        divsd   %xmm0, %xmm1
        movsd   %xmm1, (%r10,%rcx,8)
        addq    %r8, %r10
        incq    %r11
        jmp     .Li_loop
.Li_end:
        incq    %rcx
        addq    %r8, %r9
        jmp     .Lj_loop

.Lfail:
        leaq    1(%rcx), %rax
        ret

.Ldone:
        xorl    %eax, %eax
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
