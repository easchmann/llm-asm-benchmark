.globl trmm
.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    # Store m, n, alpha, A, B
    movq    %rdi, -8(%rbp)    # m
    movq    %rsi, -16(%rbp)   # n
    movsd   %xmm0, -24(%rbp)  # alpha
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Outer loop over columns of B (n iterations)
    xorl    %r15d, %r15d      # j = 0

.Lcol_loop:
    movq    -16(%rbp), %rax
    cmpq    %rax, %r15
    jge     .Ldone

    # Inner loop over rows of B (m iterations, from top to bottom)
    xorl    %r14d, %r14d      # i = 0

.Lrow_loop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r14
    jge     .Lnext_col

    # Compute dot product: sum_{k = i}^{m-1} A[k][i] * B[k][j]
    # That is: A^T B[i][j] = sum_{k=0}^{m-1} A[k][i] * B[k][j]
    # But since A is unit lower triangular, A[k][i] = 0 for k < i,
    # and for k = i, A[i][i] = 1, so sum = B[i][j] + sum_{k>i} A[k][i]*B[k][j]
    # We'll compute full sum from k = i..m-1

    movq    -8(%rbp), %rax       # m
    movq    %rax, %rcx           # k = m-1 initially for backward loop
    subq    $1, %rcx

    # Initialize accumulator with B[m-1][j] * A[m-1][i] (if m-1 >= i)
    movq    %r14, %rax           # i
    vxorpd  %xmm1, %xmm1, %xmm1  # sum = 0.0

.Ldot_loop:
    cmpq    %r14, %rcx
    jl      .Ldot_done

    # Compute index for A: A[k][i] => row k, col i => k*m + i
    movq    %rcx, %rax
    imulq   -8(%rbp), %rax       # k*m
    addq    %r14, %rax           # + i
    leaq    (%r12,%rax,8), %r8   # address of A[k][i]

    # Compute index for B: B[k][j] => k*n + j
    movq    %rcx, %rax
    imulq   -16(%rbp), %rax      # k*n
    addq    %r15, %rax           # + j
    leaq    (%r13,%rax,8), %r9   # address of B[k][j]

    movsd   (%r8), %xmm2         # A[k][i]
    movsd   (%r9), %xmm3         # B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm2  # A[k][i] * B[k][j]
    vaddsd  %xmm2, %xmm1, %xmm1  # sum += product

    decq    %rcx
    jmp     .Ldot_loop

.Ldot_done:
    # Apply alpha and store into B[i][j] = alpha * sum
    vmulsd  -24(%rbp), %xmm1, %xmm1  # alpha * sum

    # Index for B[i][j] = i*n + j
    movq    %r14, %rax
    imulq   -16(%rbp), %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %rdx
    movsd   %xmm1, (%rdx)        # store result

    incq    %r14
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r15
    jmp     .Lcol_loop

.Ldone:
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
