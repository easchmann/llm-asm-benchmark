    .text
    .p2align 4
    .globl cholesky
    .type cholesky, @function

cholesky:
    testq   %rdi, %rdi
    jle     .Lsuccess

    movq    %rdi, %rdx
    shlq    $3, %rdx                /* row stride in bytes */

    xorq    %r9, %r9                /* i = 0 */
    movq    %rsi, %r8               /* r8 = &A[i*n] */

.Louter_loop:
    xorq    %r10, %r10              /* j = 0 */
    movq    %rsi, %r11              /* r11 = &A[j*n] */

.Lcolumn_test:
    cmpq    %r9, %r10
    jge     .Ldiagonal

    /* Compute A[i,j] -= sum_{k=0}^{j-1} A[i,k] * A[j,k]. */
    movsd   (%r8,%r10,8), %xmm0
    xorq    %rcx, %rcx              /* k = 0 */
    testq   %r10, %r10
    jz      .Lstore_offdiag

.Loffdiag_dot:
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   (%r11,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r10, %rcx
    jb      .Loffdiag_dot

.Lstore_offdiag:
    divsd   (%r11,%r10,8), %xmm0    /* divide by L[j,j] */
    movsd   %xmm0, (%r8,%r10,8)
    incq    %r10
    addq    %rdx, %r11              /* next row j */
    jmp     .Lcolumn_test

.Ldiagonal:
    /* Compute the diagonal Schur complement. */
    movsd   (%r8,%r9,8), %xmm0
    xorq    %rcx, %rcx              /* k = 0 */

.Ldiag_dot:
    cmpq    %r9, %rcx
    jge     .Lcheck_positive
    movsd   (%r8,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldiag_dot

.Lcheck_positive:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            /* require value > 0 */
    jbe     .Lfailure               /* also rejects NaN */

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r8,%r9,8)

    incq    %r9
    addq    %rdx, %r8
    cmpq    %rdi, %r9
    jb      .Louter_loop

.Lsuccess:
    xorl    %eax, %eax
    ret

.Lfailure:
    leaq    1(%r9), %rax
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
