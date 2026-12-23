.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Store arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movsd   %xmm0, -8(%rbp)     # alpha
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Loop over columns j = 0..n-1
    xorl    %ebx, %ebx          # j = 0
.Lcol:
    cmpq    %r13, %rbx
    jge     .Ldone

    # Loop over rows i = 0..m-1
    xorl    %ebp, %ebp          # i = 0
.Lrow:
    cmpq    %r12, %rbp
    jge     .Lnextcol

    # Compute B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # Since A is unit lower triangular, A[k][i] = 0 for k < i, and A[i][i]=1.
    # So we start sum with B[i][j] and add for k>i.

    # B[i][j] = B + (i*n + j)*8
    movq    %rbp, %rax
    imulq   %r13, %rax          # i*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rcx # &B[i][j]
    movsd   (%rcx), %xmm1       # sum = B[i][j]

    # k = i+1 to m-1
    leaq    1(%rbp), %rcx       # k = i+1
.Ldot:
    cmpq    %r12, %rcx
    jge     .Ldotdone

    # A[k][i] = A + (k*m + i)*8
    movq    %rcx, %rax
    imulq   %r12, %rax          # k*m
    addq    %rbp, %rax          # + i
    leaq    (%r14,%rax,8), %rdx # &A[k][i]

    # B[k][j] = B + (k*n + j)*8
    movq    %rcx, %rax
    imulq   %r13, %rax          # k*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rsi # &B[k][j]

    movsd   (%rdx), %xmm2       # A[k][i]
    movsd   (%rsi), %xmm3       # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm4 # product
    vaddsd  %xmm4, %xmm1, %xmm1 # sum += product

    incq    %rcx
    jmp     .Ldot

.Ldotdone:
    vmulsd  -8(%rbp), %xmm1, %xmm1   # alpha * sum
    movq    %rbp, %rax
    imulq   %r13, %rax          # i*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rcx # &B[i][j]
    movsd   %xmm1, (%rcx)       # store result

    incq    %rbp
    jmp     .Lrow

.Lnextcol:
    incq    %rbx
    jmp     .Lcol

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
