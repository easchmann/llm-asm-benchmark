        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        /* rdi = n, rsi = A */
        leaq    0(,%rdi,8), %r9       /* row stride in bytes */
        movq    %rsi, %r10            /* address of row i */
        xorl    %r8d, %r8d            /* i = 0 */

.Louter:
        xorl    %ecx, %ecx            /* j = 0 */
        movq    %rsi, %r11            /* address of row j */

.Lcolumn:
        cmpq    %r8, %rcx
        jge     .Ldiagonal

        /* Compute L[i,j] = (A[i,j] - dot(L[i,0:j], L[j,0:j]))
                              / L[j,j]. */
        movsd   (%r10,%rcx,8), %xmm0
        xorl    %edx, %edx            /* k = 0 */
        testq   %rcx, %rcx
        je      .Loffdiag_dot_done

.Loffdiag_dot:
        movsd   (%r10,%rdx,8), %xmm1
        mulsd   (%r11,%rdx,8), %xmm1
        subsd   %xmm1, %xmm0
        incq    %rdx
        cmpq    %rcx, %rdx
        jl      .Loffdiag_dot

.Loffdiag_dot_done:
        divsd   (%r11,%rcx,8), %xmm0
        movsd   %xmm0, (%r10,%rcx,8)

        incq    %rcx
        addq    %r9, %r11
        jmp     .Lcolumn

.Ldiagonal:
        /* Compute A[i,i] - dot(L[i,0:i], L[i,0:i]). */
        movsd   (%r10,%r8,8), %xmm0
        xorl    %edx, %edx            /* k = 0 */
        testq   %r8, %r8
        je      .Ldiagonal_test

.Ldiagonal_dot:
        movsd   (%r10,%rdx,8), %xmm1
        mulsd   %xmm1, %xmm1
        subsd   %xmm1, %xmm0
        incq    %rdx
        cmpq    %r8, %rdx
        jl      .Ldiagonal_dot

.Ldiagonal_test:
        /* Fail unless the diagonal residual is strictly positive.
           The unordered (NaN) case also takes the failure branch. */
        pxor    %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     .Lfailure

        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r10,%r8,8)

        incq    %r8
        addq    %r9, %r10
        cmpq    %rdi, %r8
        jl      .Louter

        xorl    %eax, %eax
        ret

.Lfailure:
        leaq    1(%r8), %rax
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
