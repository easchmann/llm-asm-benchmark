# cholesky.S
# long cholesky(long n, double *A)
# Cholesky-Banachiewicz algorithm, in-place lower triangular factor.
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = A
#   return value in rax
#
# Register usage inside the function:
#   r12 = n
#   r13 = A (base pointer, unchanged)
#   r14 = i  (outer loop counter)
#   r15 = j  (inner loop counter)
#   rbx = k  (innermost loop counter)
#   r9  = pointer to start of row i  (A + i*n*8)
#   r10 = pointer to start of row j  (A + j*n*8)
#   r11 = n*8 (byte stride of one row)
#   rax = scratch / address of A[i][j]
#   rdx = scratch / address of A[j][j]
#   xmm0 = running sum
#   xmm1 = scratch

    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # A
    leaq    (,%r12,8), %r11     # nBytes = n*8

    xorq    %r14, %r14          # i = 0
    movq    %r13, %r9           # rowIptr = A + 0*n*8

.Louter_loop:
    cmp     %r12, %r14          # i - n
    jge     .Ldone_zero         # i >= n -> finished successfully

    xorq    %r15, %r15          # j = 0
    movq    %r13, %r10          # rowJptr = A + 0*n*8

.Linner_loop:
    cmp     %r14, %r15          # j - i
    jg      .Lend_inner         # j > i -> inner loop over

    leaq    (%r9, %r15, 8), %rax    # address of A[i][j]
    movsd   (%rax), %xmm0           # sum = A[i][j]

    xorq    %rbx, %rbx              # k = 0
.Lk_loop:
    cmp     %r15, %rbx           # k - j
    jge     .Lend_k              # k >= j -> done

    movsd   (%r9, %rbx, 8), %xmm1   # A[i][k]
    mulsd   (%r10, %rbx, 8), %xmm1  # * A[j][k]
    subsd   %xmm1, %xmm0            # sum -= L[i][k]*L[j][k]

    incq    %rbx
    jmp     .Lk_loop
.Lend_k:

    cmp     %r15, %r14
    je      .Ldiag              # i == j -> diagonal element

    # off-diagonal: L[i][j] = sum / L[j][j]
    leaq    (%r10, %r15, 8), %rdx   # address of A[j][j]
    movsd   (%rdx), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    jmp     .Lnext_j

.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0        # compare sum with 0.0
    jbe     .Lnotpositive       # sum <= 0 (or unordered) -> fail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax)

.Lnext_j:
    incq    %r15
    addq    %r11, %r10          # rowJptr += nBytes
    jmp     .Linner_loop

.Lend_inner:
    incq    %r14
    addq    %r11, %r9           # rowIptr += nBytes
    jmp     .Louter_loop

.Ldone_zero:
    xorq    %rax, %rax
    jmp     .Lepilogue

.Lnotpositive:
    leaq    1(%r14), %rax       # return i+1
    jmp     .Lepilogue

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
