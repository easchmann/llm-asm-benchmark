# long cholesky(long n, double *A)
#
# rdi = n, rsi = A
#
# for j in 0..n-1:
#   d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
#   if (d <= 0) return j+1
#   A[j][j] = sqrt(d)
#   for i in j+1..n-1:
#     A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
# return 0

.globl cholesky
.type cholesky,@function

cholesky:
    # rdi = n, rsi = A
    testq   %rdi, %rdi
    jle     .Lret0

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # A base

    xorq    %rbx, %rbx      # j = 0

.Lcol_loop:
    cmpq    %r15, %rbx
    jge     .Ldone_ok

    # compute row pointer for row j: rowj = A + j*n*8
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r12   # r12 = &A[j*n]  (row j base)

    # sum over k=0..j-1 of A[j][k]^2  -> xmm0
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx            # k = 0

.Ldiag_sum_loop:
    cmpq    %rbx, %rcx
    jge     .Ldiag_sum_done
    vmovsd  (%r12,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Ldiag_sum_loop

.Ldiag_sum_done:
    # d = A[j][j] - sum
    vmovsd  (%r12,%rbx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1    # xmm1 = d

    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    # need d > 0 ; if not, return j+1
    jbe     .Lfail

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx,8)   # A[j][j] = sqrt(d)

    # now for i = j+1 .. n-1:
    #   A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
    movq    %rbx, %r13
    incq    %r13                  # i = j+1

.Lrow_loop:
    cmpq    %r15, %r13
    jge     .Lcol_next

    # rowi = A + i*n*8
    movq    %r13, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %rdx   # rdx = &A[i*n]

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx

.Lrow_sum_loop:
    cmpq    %rbx, %rcx
    jge     .Lrow_sum_done
    vmovsd  (%rdx,%rcx,8), %xmm3
    vmovsd  (%r12,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %rcx
    jmp     .Lrow_sum_loop

.Lrow_sum_done:
    vmovsd  (%rdx,%rbx,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3
    vdivsd  %xmm1, %xmm3, %xmm3    # divide by A[j][j] (still in xmm1)
    vmovsd  %xmm3, (%rdx,%rbx,8)

    incq    %r13
    jmp     .Lrow_loop

.Lcol_next:
    incq    %rbx
    jmp     .Lcol_loop

.Ldone_ok:
    xorq    %rax, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lfail:
    leaq    1(%rbx), %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lret0:
    xorq    %rax, %rax
    ret

.size cholesky,.-cholesky
