.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Store arguments in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movsd   %xmm0, (%rsp)       # alpha
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Loop over columns j = 0..n-1
    xorl    %ebx, %ebx          # j = 0
.Lcol:
    cmpq    %r13, %rbx
    jge     .Ldone

    # Loop over rows i = 0..m-1
    xorl    %r9d, %r9d          # i = 0 (use r9 which is caller-saved but we'll preserve it)
    # Actually need callee-saved for i since it's used across calls? No calls here.
    # But we can use a caller-saved register since we make no calls.
    # Let's use r8 for i.
    xorl    %r8d, %r8d          # i = 0

.Lrow:
    cmpq    %r12, %r8
    jge     .Lnextcol

    # Compute B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # Since A is unit lower triangular, A[k][i] = 0 for k < i, and A[i][i]=1.
    # So we start sum with B[i][j] and add for k>i.

    # B[i][j] = B + (i*n + j)*8
    movq    %r8, %rax
    imulq   %r13, %rax          # i*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rcx # &B[i][j]
    movsd   (%rcx), %xmm1       # sum = B[i][j]

    # k = i+1 to m-1
    leaq    1(%r8), %rdx        # k = i+1 (rdx is caller-saved, fine)
.Ldot:
    cmpq    %r12, %rdx
    jge     .Ldotdone

    # A[k][i] = A + (k*m + i)*8
    movq    %rdx, %rax
    imulq   %r12, %rax          # k*m
    addq    %r8, %rax           # + i
    leaq    (%r14,%rax,8), %rsi # &A[k][i]

    # B[k][j] = B + (k*n + j)*8
    movq    %rdx, %rax
    imulq   %r13, %rax          # k*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rdi # &B[k][j]

    movsd   (%rsi), %xmm2       # A[k][i]
    movsd   (%rdi), %xmm3       # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm4 # product
    vaddsd  %xmm4, %xmm1, %xmm1 # sum += product

    incq    %rdx
    jmp     .Ldot

.Ldotdone:
    vmulsd  (%rsp), %xmm1, %xmm1   # alpha * sum
    movq    %r8, %rax
    imulq   %r13, %rax          # i*n
    addq    %rbx, %rax          # + j
    leaq    (%r15,%rax,8), %rcx # &B[i][j]
    movsd   %xmm1, (%rcx)       # store result

    incq    %r8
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
    ret
