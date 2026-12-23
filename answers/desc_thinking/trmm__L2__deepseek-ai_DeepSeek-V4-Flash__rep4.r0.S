.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, rdx=alpha, rcx=A, r8=B
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Keep alpha in xmm0 for scalar use (may be needed later)
    # Convert alpha to a vector register for AVX
    vbroadcastsd   %xmm0, %ymm0      # ymm0 = {alpha, alpha, alpha, alpha}
    movsd   %xmm0, -8(%rbp)          # save scalar alpha for later (not used much)

    # r9 = m, r10 = n
    movq    %rdi, %r9               # m
    movq    %rsi, %r10              # n
    movq    %rcx, %r11              # A ptr
    movq    %r8, %r12               # B ptr

    # Loop over columns of B (j = 0 .. n-1)
    xorl    %r13d, %r13d            # j = 0
.Lcol_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # For each column j, we compute
    #   B[i][j] = alpha * ( A^T B )[i][j] = alpha * sum_{k=i..m-1} A[k][i] * B[k][j]
    # But since A is unit lower triangular with 1’s on diagonal, we can handle it
    # by forward substitution: for i from 0 to m-1:
    #   B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
    # Because A^T: (i,j) of A^T is A[j][i]

    # Save pointer to current B column
    leaq    (%r12,%r13,8), %r14     # B_column = B + j*8

    # Loop over i = 0 .. m-1
    xorl    %r15d, %r15d            # i = 0
.Lrow_loop:
    cmpq    %r9, %r15
    jge     .Lnext_col

    # Compute sum = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
    # Start with alpha * B[i][j]
    movq    (%r14,%r15,8), %rax      # B[i][j]
    vmovq   %rax, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1     # alpha * B[i][j]

    # Now accumulate sum over k = i+1 .. m-1: alpha * A[k][i] * B[k][j]
    movq    %r15, %rbx
    incq    %rbx                     # k = i+1
.Linner_loop:
    cmpq    %r9, %rbx
    jge     .Lstore

    # A[k][i] is at index k*m + i in row-major
    imulq   %r9, %rbx, %rcx         # rcx = k*m
    addq    %r15, %rcx              # rcx = k*m + i
    movq    (%r11,%rcx,8), %rdx     # A[k][i]
    vmovq   %rdx, %xmm2
    # B[k][j]
    movq    (%r14,%rbx,8), %rdx     # B[k][j]
    vmovq   %rdx, %xmm3
    vmulsd  %xmm2, %xmm3, %xmm2     # A[k][i] * B[k][j]
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * ( ... )
    vaddsd  %xmm2, %xmm1, %xmm1     # sum += alpha * A[k][i] * B[k][j]

    incq    %rbx
    jmp     .Linner_loop

.Lstore:
    # Store back B[i][j] = sum
    vmovq   %xmm1, (%r14,%r15,8)

    incq    %r15
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r13
    jmp     .Lcol_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
