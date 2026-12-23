    .text
    .globl  cholesky
    .type   cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp          # align stack (optional)

    # r12 = n
    movq    %rdi, %r12
    # r13 = A
    movq    %rsi, %r13

    xorl    %r14d, %r14d      # j = 0

.Louter:
    cmpq    %r12, %r14
    jge     .Ldone

    # compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    # address: A + j*n*8 + j*8 = A + (j*n + j)*8
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    leaq    (%r13,%rax,8), %r15   # r15 = &A[j][j]

    pxor    %xmm7, %xmm7      # sum = 0.0
    xorl    %ecx, %ecx        # k = 0

.Lsumdiag:
    cmpq    %r14, %rcx
    jge     .Lcheckdiag

    # get A[j][k]
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm0
    mulsd   %xmm0, %xmm0
    addsd   %xmm0, %xmm7
    incq    %rcx
    jmp     .Lsumdiag

.Lcheckdiag:
    movsd   (%r15), %xmm0
    subsd   %xmm7, %xmm0
    # if not (d > 0) return j+1
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail

    # A[j][j] = sqrt(d)
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15)

    # Loop over i = j+1 .. n-1
    leaq    1(%r14), %rbx     # i = j+1
.Lrowloop:
    cmpq    %r12, %rbx
    jge     .Lnextcol

    # sum = 0.0
    pxor    %xmm6, %xmm6      # sum
    xorl    %ecx, %ecx        # k = 0

.Lsumrow:
    cmpq    %r14, %rcx
    jge     .Lfinalize

    # A[i][k] * A[j][k]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm0   # A[i][k]

    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    movsd   (%r13,%rax,8), %xmm1   # A[j][k]

    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm6
    incq    %rcx
    jmp     .Lsumrow

.Lfinalize:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    movsd   (%r13,%rax,8), %xmm0
    subsd   %xmm6, %xmm0
    divsd   (%r15), %xmm0
    movsd   %xmm0, (%r13,%rax,8)

    incq    %rbx
    jmp     .Lrowloop

.Lnextcol:
    incq    %r14
    jmp     .Louter

.Lfail:
    leaq    1(%r14), %rax
    jmp     .Lreturn
.Ldone:
    xorl    %eax, %eax
.Lreturn:
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cholesky, .-cholesky
