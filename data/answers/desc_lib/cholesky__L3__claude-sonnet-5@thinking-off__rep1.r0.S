# long cholesky(long n, double *A)
#
# Computes Cholesky factorization A = L * L^T using only the lower
# triangle of A (row-major, A[i*n+j]), overwriting the lower triangle
# (including diagonal) with L. Upper triangle left unchanged.
#
# Returns 0 on success, or k+1 if the leading (k+1)x(k+1) block is not
# positive definite (smallest such k).
#
# Standard algorithm:
# for j = 0 .. n-1:
#   s = A[j,j] - sum_{k=0}^{j-1} L[j,k]^2
#   if s <= 0: return j+1
#   L[j,j] = sqrt(s)
#   for i = j+1 .. n-1:
#     s = A[i,j] - sum_{k=0}^{j-1} L[i,k]*L[j,k]
#     L[i,j] = s / L[j,j]
#
# Registers:
# rdi = n, rsi = A (base pointer)
# We'll use r8 = n, r9 = A
# r10 = j, r11 = i, rcx = k loop counter
# xmm regs for accumulation

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8        # n
    movq    %rsi, %r9        # A

    xorq    %r10, %r10       # j = 0

.Louter:
    cmpq    %r8, %r10
    jge     .Ldone_success

    # Compute diagonal entry: s = A[j,j] - sum_{k=0}^{j-1} L[j,k]^2
    # address of A[j,j] = A + (j*n + j)*8
    movq    %r10, %rax
    imulq   %r8, %rax        # j*n
    addq    %r10, %rax       # j*n + j
    leaq    (%r9,%rax,8), %r12   # r12 = &A[j,j]

    movsd   (%r12), %xmm0    # s = A[j,j]

    # base of row j: &A[j*0 ... ] actually row j starts at A + j*n*8
    movq    %r10, %r13
    imulq   %r8, %r13
    leaq    (%r9,%r13,8), %r13   # r13 = &A[j,0] = start of row j

    xorq    %rcx, %rcx       # k = 0
    vxorpd  %ymm1, %ymm1, %ymm1  # accumulator for sum of squares (4 doubles)

.Ldiag_sumsq_vec:
    movq    %r10, %rax
    subq    %rcx, %rax       # remaining = j - k
    cmpq    $4, %rax
    jl      .Ldiag_sumsq_scalar
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $4, %rcx
    jmp     .Ldiag_sumsq_vec

.Ldiag_sumsq_scalar:
    # horizontal sum of ymm1 into xmm3
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm3
    haddpd  %xmm3, %xmm3
    subsd   %xmm3, %xmm0     # s -= sumsq_vec

.Ldiag_sumsq_tail:
    cmpq    %r10, %rcx
    jge     .Ldiag_sumsq_done
    movsd   (%r13,%rcx,8), %xmm4
    mulsd   %xmm4, %xmm4
    subsd   %xmm4, %xmm0
    incq    %rcx
    jmp     .Ldiag_sumsq_tail

.Ldiag_sumsq_done:
    # check s > 0
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r12)    # L[j,j] = sqrt(s)

    # Now for i = j+1 .. n-1:
    leaq    1(%r10), %r11    # i = j+1

.Linner_i:
    cmpq    %r8, %r11
    jge     .Lnext_j

    # row i base: &A[i*n]
    movq    %r11, %rax
    imulq   %r8, %rax
    leaq    (%r9,%rax,8), %r14   # r14 = &A[i,0]

    movsd   (%r14,%r10,8), %xmm6   # s = A[i,j]

    xorq    %rcx, %rcx
    vxorpd  %ymm7, %ymm7, %ymm7

.Lij_sum_vec:
    movq    %r10, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lij_sum_scalar
    vmovupd (%r14,%rcx,8), %ymm8
    vmovupd (%r13,%rcx,8), %ymm9
    vmulpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    addq    $4, %rcx
    jmp     .Lij_sum_vec

.Lij_sum_scalar:
    vextractf128 $1, %ymm7, %xmm10
    vaddpd  %xmm10, %xmm7, %xmm10
    haddpd  %xmm10, %xmm10
    subsd   %xmm10, %xmm6

.Lij_sum_tail:
    cmpq    %r10, %rcx
    jge     .Lij_sum_done
    movsd   (%r14,%rcx,8), %xmm11
    movsd   (%r13,%rcx,8), %xmm12
    mulsd   %xmm12, %xmm11
    subsd   %xmm11, %xmm6
    incq    %rcx
    jmp     .Lij_sum_tail

.Lij_sum_done:
    divsd   %xmm0, %xmm6      # s / L[j,j]
    movsd   %xmm6, (%r14,%r10,8)   # L[i,j] = result

    incq    %r11
    jmp     .Linner_i

.Lnext_j:
    incq    %r10
    jmp     .Louter

.Ldone_success:
    xorq    %rax, %rax
    jmp     .Lret

.Lfail:
    leaq    1(%r10), %rax    # return j+1

.Lret:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
