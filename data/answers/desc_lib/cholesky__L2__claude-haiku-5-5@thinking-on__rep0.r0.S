/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorization of a symmetric positive-definite n x n
 * row-major matrix. Only the lower triangle (j <= i) is read and written.
 * Returns 0 on success. If the leading (i+1) x (i+1) block is not positive
 * definite, returns i+1 for the first such i.
 *
 * Register use (all caller-saved, so no pushes are needed):
 *   rdi = n (argument, not modified)
 *   rsi = A (argument, not modified)
 *   r8  = n
 *   r9  = row stride in bytes (n*8)
 *   r10 = i (row index)
 *   r11 = pointer to row i
 *   rdx = j (column index)
 *   rcx = pointer to row j
 *   rax = k (inner loop index) / return value
 *   xmm0 = s (current entry being reduced)
 *   xmm1 = dot-product accumulator / zero / L[j][j]
 *   xmm2 = scratch product
 */

    .text
    .globl  cholesky
    .type   cholesky, @function

cholesky:
    movq    %rdi, %r8                  # r8  = n
    leaq    (,%rdi,8), %r9             # r9  = stride = n*8
    xorq    %r10, %r10                 # i = 0
    movq    %rsi, %r11                 # rowi = A

.Li:
    cmpq    %r8, %r10                  # i < n ?
    jge     .Ldone

    xorq    %rdx, %rdx                 # j = 0
    movq    %rsi, %rcx                 # rowj = A

.Lj:
    cmpq    %r10, %rdx                 # j > i ?  -> next row
    jg      .Lnexti

    # s = A[i][j] - sum_{k<j} L[i][k] * L[j][k]
    movsd   (%r11,%rdx,8), %xmm0       # s = A[i][j]
    xorpd   %xmm1, %xmm1               # acc = 0
    xorq    %rax, %rax                 # k = 0

.Lk:
    cmpq    %rdx, %rax                 # k < j ?
    jge     .Lkdone
    movsd   (%r11,%rax,8), %xmm2       # L[i][k]
    mulsd   (%rcx,%rax,8), %xmm2       # * L[j][k]
    addsd   %xmm2, %xmm1
    incq    %rax
    jmp     .Lk

.Lkdone:
    subsd   %xmm1, %xmm0               # s -= acc
    cmpq    %r10, %rdx                 # j == i ?
    je      .Ldiag

    # Off-diagonal: L[i][j] = s / L[j][j]
    movsd   (%rcx,%rdx,8), %xmm1       # L[j][j]
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx,8)
    incq    %rdx
    addq    %r9, %rcx
    jmp     .Lj

.Ldiag:
    # Need s > 0 (also rejects NaN, since ucomisd sets CF=ZF=1 on unordered)
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0               # compare xmm0 (s) with 0
    ja      .Lok
    movq    %r10, %rax
    incq    %rax                       # return i + 1
    ret

.Lok:
    sqrtsd  %xmm0, %xmm0               # L[i][i] = sqrt(s)
    movsd   %xmm0, (%r11,%rdx,8)
    incq    %rdx
    addq    %r9, %rcx
    jmp     .Lj

.Lnexti:
    incq    %r10
    addq    %r9, %r11
    jmp     .Li

.Ldone:
    xorl    %eax, %eax                 # return 0
    ret

    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
