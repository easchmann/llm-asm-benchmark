# Cholesky factorisation, row-major, lower triangle only.
# long cholesky(long n, double *A)   -- rdi = n, rsi = A
#
# Register use:
#   rdi = n            rsi = A (base, also row 0)
#   r8  = i            r9  = j           rcx = k
#   r10 = n*8 (row stride in bytes)
#   r12 = pointer to row i     r13 = pointer to row j
#   xmm0 = running sum, xmm1 = temp, xmm2 = divisor, xmm3 = 0.0

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %r12
    pushq   %r13
    pxor    %xmm3, %xmm3            # xmm3 = 0.0
    lea     (,%rdi,8), %r10         # r10 = n*8 (row stride)
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r12              # row i pointer = A

.Louter_i:
    cmpq    %rdi, %r8
    jge     .Ldone
    movq    %rsi, %r13              # row j pointer = A (j = 0)
    xorl    %r9d, %r9d              # j = 0

.Louter_j:
    cmpq    %r8, %r9                # while j < i
    jge     .Ldiag

    # s = A[i][j] - sum_{k<j} L[i][k]*L[j][k]
    xorl    %ecx, %ecx
    movsd   (%r12,%r9,8), %xmm0
.Lk1:
    cmpq    %r9, %rcx
    jge     .Lk1_done
    movsd   (%r12,%rcx,8), %xmm1
    mulsd   (%r13,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1
.Lk1_done:
    # L[i][j] = s / L[j][j]
    movsd   (%r13,%r9,8), %xmm2
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%r12,%r9,8)

    incq    %r9
    addq    %r10, %r13              # next row j
    jmp     .Louter_j

.Ldiag:
    # s = A[i][i] - sum_{k<i} L[i][k]^2
    movsd   (%r12,%r8,8), %xmm0
    xorl    %ecx, %ecx
.Lk2:
    cmpq    %r8, %rcx
    jge     .Lk2_done
    movsd   (%r12,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk2
.Lk2_done:
    # Fail unless s > 0 (also catches NaN, since unordered sets ZF/CF).
    ucomisd %xmm3, %xmm0
    jbe     .Lfail
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r12,%r8,8)

    incq    %r8
    addq    %r10, %r12              # next row i
    jmp     .Louter_i

.Lfail:
    leaq    1(%r8), %rax            # return i + 1
    jmp     .Lret

.Ldone:
    xorl    %eax, %eax              # return 0
.Lret:
    popq    %r13
    popq    %r12
    ret

    .size cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
