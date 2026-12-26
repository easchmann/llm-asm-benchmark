# long cholesky(long n, double *A)
#
# In-place Cholesky factorization of an n x n row-major matrix A.
# Returns 0 on success, or j+1 (1-based column index) when a pivot
# is not strictly positive (also covers NaN).
#
# GNU assembler, AT&T syntax, x86-64 Linux System V ABI.
# Uses SSE2 scalar double-precision instructions only.

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r8
    shlq    $3, %r8             # r8 = 8*n : row stride in bytes
    movq    %rsi, %r13          # r13 = &A[j][0]  (row j base pointer)
    xorl    %r12d, %r12d        # j = 0

.Lcol_loop:
    # ------------------------------------------------------------------
    # d = A[j][j] - sum over k of A[j][k]^2   (k = 0 .. j-1)
    # ------------------------------------------------------------------
    movsd   (%r13,%r12,8), %xmm0    # xmm0 = A[j][j]
    pxor    %xmm1, %xmm1            # xmm1 = accumulated sum = 0
    leaq    (%r13,%r12,8), %rax     # rax = &A[j][j] = end of k range
    movq    %r13, %rcx              # rcx = &A[j][0]
.Ldiag_sum:
    cmpq    %rax, %rcx
    jae     .Ldiag_done
    movsd   (%rcx), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    addq    $8, %rcx
    jmp     .Ldiag_sum
.Ldiag_done:
    subsd   %xmm1, %xmm0            # xmm0 = d

    # ------------------------------------------------------------------
    # When !(d > 0), return j + 1.  comisd + ja: "above" is taken
    # only when d > 0, which rejects NaN as well as d <= 0.
    # ------------------------------------------------------------------
    xorps   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lcol_ok
    leaq    1(%r12), %rax
    jmp     .Lreturn
.Lcol_ok:
    sqrtsd  %xmm0, %xmm3            # xmm3 = sqrt(d) (kept as divisor)
    movsd   %xmm3, (%r13,%r12,8)    # A[j][j] = sqrt(d)

    # ------------------------------------------------------------------
    # For i = j+1 .. n-1:
    #   A[i][j] = (A[i][j] - dot(A[i][0..j-1], A[j][0..j-1])) / A[j][j]
    # ------------------------------------------------------------------
    leaq    1(%r12), %rbx           # i = j + 1
    movq    %r13, %r14
    addq    %r8, %r14               # r14 = &A[i][0] (row i base pointer)
.Lrow_loop:
    cmpq    %rdi, %rbx
    jge     .Lcol_next

    movq    %r13, %rcx              # rcx walks row j
    movq    %r14, %rdx              # rdx walks row i
    pxor    %xmm1, %xmm1            # xmm1 = accumulated dot product
.Ldot:
    cmpq    %rax, %rcx
    jae     .Ldot_done
    movsd   (%rcx), %xmm2
    movsd   (%rdx), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %rcx
    addq    $8, %rdx
    jmp     .Ldot
.Ldot_done:
    movsd   (%r14,%r12,8), %xmm0    # xmm0 = A[i][j]
    subsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%r14,%r12,8)    # A[i][j] = result

    addq    %r8, %r14
    incq    %rbx
    jmp     .Lrow_loop

.Lcol_next:
    addq    %r8, %r13               # advance row j base pointer
    incq    %r12                    # j++
    cmpq    %rdi, %r12
    jl      .Lcol_loop

    xorl    %eax, %eax              # return 0
.Lreturn:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   cholesky, .-cholesky
