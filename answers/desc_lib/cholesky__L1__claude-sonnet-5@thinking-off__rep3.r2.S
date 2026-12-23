# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# For each column j from 0 to n-1:
#   d = A[j*n+j] - sum_{k=0}^{j-1} A[j*n+k]^2
#   when d is not positive, return j+1
#   A[j*n+j] = sqrt(d)
#   for i in j+1..n-1:
#     s = sum_{k=0}^{j-1} A[i*n+k]*A[j*n+k]
#     A[i*n+j] = (A[i*n+j] - s) / A[j*n+j]
# return 0 on success

.globl cholesky
.type cholesky,@function

cholesky:
    # rdi = n, rsi = A
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Lret0

    xorq    %r8, %r8          # j = 0
.Lcol_loop:
    cmpq    %rdi, %r8
    jge     .Lret0

    # compute row offset for j: rowJ = A + j*n*8
    movq    %r8, %r9
    imulq   %rdi, %r9         # r9 = j*n
    leaq    (%rsi,%r9,8), %r10 # r10 = &A[j*n]  (rowJ base)

    # d = A[j*n+j]
    movsd   (%r10,%r8,8), %xmm0

    # sum over k=0..j-1 of A[j*n+k]^2
    xorq    %rcx, %rcx         # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1  # accumulator (scalar low)

.Lsum_jj:
    cmpq    %r8, %rcx
    jge     .Lsum_jj_done
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lsum_jj

.Lsum_jj_done:
    subsd   %xmm1, %xmm0       # d = A[j][j] - sum

    # check d > 0; otherwise fail
    vxorpd  %xmm3, %xmm3, %xmm3
    comisd  %xmm3, %xmm0       # compare d (xmm0) with 0.0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0       # d = sqrt(d)
    movsd   %xmm0, (%r10,%r8,8) # A[j][j] = sqrt(d)

    # for i in j+1..n-1:
    movq    %r8, %r11
    incq    %r11               # i = j+1
.Lrow_loop:
    cmpq    %rdi, %r11
    jge     .Lrow_done

    # rowI = A + i*n*8
    movq    %r11, %r12
    imulq   %rdi, %r12
    leaq    (%rsi,%r12,8), %r13  # r13 = &A[i*n]

    # s = sum_{k=0}^{j-1} A[i*n+k]*A[j*n+k]
    xorq    %rcx, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4

.Lsum_ij:
    cmpq    %r8, %rcx
    jge     .Lsum_ij_done
    movsd   (%r13,%rcx,8), %xmm5
    movsd   (%r10,%rcx,8), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    incq    %rcx
    jmp     .Lsum_ij

.Lsum_ij_done:
    movsd   (%r13,%r8,8), %xmm7   # A[i][j]
    subsd   %xmm4, %xmm7          # A[i][j] - s
    divsd   %xmm0, %xmm7          # divide by A[j][j] (sqrt(d))
    movsd   %xmm7, (%r13,%r8,8)

    incq    %r11
    jmp     .Lrow_loop

.Lrow_done:
    incq    %r8
    jmp     .Lcol_loop

.Lfail:
    leaq    1(%r8), %rax
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lret0:
    xorq    %rax, %rax
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size cholesky, .-cholesky
