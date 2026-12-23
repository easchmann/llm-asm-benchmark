    .text
    .globl  cholesky
    .type   cholesky, @function

// long cholesky(long n, double *A)
// rdi = n, rsi = A
cholesky:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    // r8 = n
    movq    %rdi, %r8
    // r9 = A
    movq    %rsi, %r9
    // check n >= 1 (not needed as function is called only with n>=1, but convenient)
    cmpq    $0, %r8
    jle     .Lerror

    // Loop over k = 0 .. n-1
    xorl    %r10d, %r10d          // k = 0
.Lkloop:
    cmpq    %r8, %r10
    jge     .Ldone

    // Compute the diagonal element: A[k*n + k]
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r10, %rax
    leaq    (%r9,%rax,8), %r11   // r11 = &A[k*n + k]

    // If k == 0, we don't have previous columns to subtract
    cmpq    $0, %r10
    je      .Ldiagonal

    // For j = 0 .. k-1, subtract L[k][j]^2 from diagonal
    xorl    %r12d, %r12d          // j = 0
.Lcolsub:
    cmpq    %r10, %r12
    jge     .Ldiagonal

    // Load L[k][j] (which is A[k*n + j])
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    leaq    (%r9,%rax,8), %r13
    movsd   (%r13), %xmm0

    // Square and subtract
    mulsd   %xmm0, %xmm0
    movsd   (%r11), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)

    incq    %r12
    jmp     .Lcolsub

.Ldiagonal:
    // Check if diagonal > 0: if not, return error
    movsd   (%r11), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lerror_k

    // Take sqrt of diagonal
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11)

    // If k == n-1, we're done
    movq    %r10, %rax
    incq    %rax
    cmpq    %r8, %rax
    je      .Lnextk

    // For i = k+1 .. n-1, compute L[i][k] = A[i][k] / L[k][k]
    leaq    1(%r10), %r12         // i = k+1
.Lirow:
    cmpq    %r8, %r12
    jge     .Lnextk

    // For j = 0 .. k-1, subtract L[i][j]*L[k][j] from A[i][k]
    // A[i][k] is at i*n + k
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %r10, %rax
    leaq    (%r9,%rax,8), %r13

    xorl    %r14d, %r14d          // j = 0
.Lsubmul:
    cmpq    %r10, %r14
    jge     .Ldivide

    // Load L[i][j] = A[i*n + j]
    movq    %r12, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    leaq    (%r9,%rax,8), %r15
    movsd   (%r15), %xmm0

    // Load L[k][j] = A[k*n + j]
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %r14, %rax
    leaq    (%r9,%rax,8), %rbx
    movsd   (%rbx), %xmm1

    mulsd   %xmm1, %xmm0
    movsd   (%r13), %xmm2
    subsd   %xmm0, %xmm2
    movsd   %xmm2, (%r13)

    incq    %r14
    jmp     .Lsubmul

.Ldivide:
    // Divide A[i][k] by diagonal L[k][k]
    movsd   (%r11), %xmm1
    movsd   (%r13), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13)

    incq    %r12
    jmp     .Lirow

.Lnextk:
    incq    %r10
    jmp     .Lkloop

.Ldone:
    xorl    %eax, %eax
    jmp     .Lreturn

.Lerror_k:
    // return k+1
    leaq    1(%r10), %rax
    jmp     .Lreturn

.Lerror:
    movl    $1, %eax

.Lreturn:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size   cholesky, .-cholesky
