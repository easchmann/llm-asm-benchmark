# cholesky(long n, double *A)  -- in-place Cholesky factorization, row-major
# Returns 0 on success, or k+1 where k is the smallest index such that the
# leading (k+1)x(k+1) submatrix is not positive definite.
#
# Register usage:
#   r8  = n
#   rbp = A (base pointer)
#   r9  = i (row index)
#   r10 = j (column index) / i at diagonal step
#   r12 = pointer to row i
#   r13 = pointer to row j
#   rcx = k (inner loop index)
#   xmm0 = running value, xmm1 = dot accumulator, xmm2 = temp, xmm3 = 0.0

        .text
        .globl  cholesky
        .type   cholesky, @function

cholesky:
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r8               # n
        movq    %rsi, %rbp              # A
        xorq    %r9, %r9                # i = 0

.Louter:
        cmpq    %r8, %r9                # i < n ?
        jge     .Ldone

        movq    %r9, %rax
        imulq   %r8, %rax               # i*n
        leaq    (%rbp,%rax,8), %r12     # r12 = &A[i][0]

        xorq    %r10, %r10              # j = 0

.Lj:
        cmpq    %r9, %r10               # j < i ?
        jge     .Ldiag

        movq    %r10, %rax
        imulq   %r8, %rax               # j*n
        leaq    (%rbp,%rax,8), %r13     # r13 = &A[j][0]

        # dot = sum_{k<j} L[i][k] * L[j][k]
        xorpd   %xmm1, %xmm1
        xorq    %rcx, %rcx
.Ldot1:
        cmpq    %r10, %rcx
        jge     .Ldot1_done
        movsd   (%r12,%rcx,8), %xmm2
        mulsd   (%r13,%rcx,8), %xmm2
        addsd   %xmm2, %xmm1
        incq    %rcx
        jmp     .Ldot1
.Ldot1_done:
        movsd   (%r12,%r10,8), %xmm0    # A[i][j]
        subsd   %xmm1, %xmm0            # A[i][j] - dot
        divsd   (%r13,%r10,8), %xmm0    # / L[j][j]
        movsd   %xmm0, (%r12,%r10,8)    # L[i][j]

        incq    %r10
        jmp     .Lj

.Ldiag:
        # r10 == i here. s = A[i][i] - sum_{k<i} L[i][k]^2
        movsd   (%r12,%r9,8), %xmm0
        xorpd   %xmm1, %xmm1
        xorq    %rcx, %rcx
.Ldot2:
        cmpq    %r9, %rcx
        jge     .Ldot2_done
        movsd   (%r12,%rcx,8), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        incq    %rcx
        jmp     .Ldot2
.Ldot2_done:
        subsd   %xmm1, %xmm0

        # Require s > 0 (false for NaN, since ucomisd sets CF=1 for unordered)
        xorpd   %xmm3, %xmm3
        ucomisd %xmm3, %xmm0
        ja      .Lpos
        leaq    1(%r9), %rax            # return i+1
        jmp     .Lret

.Lpos:
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (%r12,%r9,8)     # L[i][i]
        incq    %r9
        jmp     .Louter

.Ldone:
        xorq    %rax, %rax              # return 0

.Lret:
        popq    %r13
        popq    %r12
        popq    %rbp
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
