# trmm.S - Compute B = alpha * A^T * B
# A is unit lower triangular (diagonal = 1, only below diagonal stored)
# B is m x n, row-major

    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Arguments: 
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    # Since we need to compute B = alpha * A^T * B,
    # we can compute C = alpha * B^T * A first (B^T is n x m)
    # Actually, easier: we compute for each j column of B, y = alpha * A^T * x
    # where x is a column of B (B_j). 
    # A^T is upper triangular (with diagonal 1). So:
    # y[i] = alpha * (x[i] + sum_{k>i} A[k][i] * x[k])
    # (since A[k][i] = 0 for k<=i except diagonal=1)
    # Wait, let's derive properly.

    # We want B = alpha * A^T * B. Element (i,j) of result:
    # result[i][j] = alpha * sum_{k=0}^{m-1} A^T[i][k] * B[k][j]
    #             = alpha * sum_{k=0}^{m-1} A[k][i] * B[k][j]
    # A is unit lower triangular: A[i][i]=1, A[k][i]=0 if k<i.
    # So sum over k from i to m-1: 
    # result[i][j] = alpha * (1*B[i][j] + sum_{k>i} A[k][i] * B[k][j])
    # That's a backward substitution.

    # We'll implement column-wise: for each column j, compute new B[0..m-1][j]
    # using backward substitution.

    movq    %rdi, %r8               # r8 = m
    movq    %rsi, %r9               # r9 = n
    movsd   %xmm0, %xmm15           # save alpha

    # Precompute nothing in particular - we'll use dynamic sizes.

    # Outer loop over columns of B (j from 0 to n-1)
    xorq    %r13, %r13              # r13 = j
.Lcol_loop:
    cmpq    %r9, %r13
    jge     .Ldone

    # Process column j: B[0..m-1][j]
    # We'll compute new values into a temporary space? No, we can do in-place
    # since B[i][j] for i from m-1 down to 0 uses only B[k][j] with k>=i,
    # so we can overwrite B[i][j] after using it for smaller i (since we go downward)

    # For i from m-1 down to 0:
    #   acc = B[i][j]
    #   for k from i+1 to m-1: acc += A[k][i] * B[k][j]
    #   B[i][j] = alpha * acc

    # Let's do i loop from m-1 down to 0
    leaq    (%r8,%r8,1), %rax       # 2*m
    leaq    (%rax,%rax,1), %rax     # 4*m
    negq    %rax                    # -4*m
    movq    %rax, %r15              # stride used later? not really needed.

    movq    %r8, %r10               # r10 = i, starting at m-1
    subq    $1, %r10
.Li_loop:
    cmpq    $0, %r10
    jl      .Lnext_col

    # Compute acc = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # First, load B[i][j]
    movq    %r10, %r11              # i
    imulq   %r9, %r11               # i*n
    addq    %r13, %r11              # + j -> index in B
    movq    %rcx, %rax              # base of B
    leaq    (%rax,%r11,8), %rax     # &B[i][j]
    movsd   (%rax), %xmm0           # acc = B[i][j]

    # Now k loop from i+1 to m-1
    movq    %r10, %r12              # k = i+1
    incq    %r12
.Lk_loop:
    cmpq    %r8, %r12               # k < m?
    jge     .Lk_done

    # A[k][i] - row k, col i. layout: A[k*m + i]
    movq    %r12, %r14              # k
    imulq   %r8, %r14               # k*m
    addq    %r10, %r14              # + i -> index
    movq    %rdx, %rbx              # base of A
    leaq    (%rbx,%r14,8), %rbx     # &A[k][i]
    movsd   (%rbx), %xmm1           # A[k][i]

    # B[k][j] - row k, col j
    movq    %r12, %r14              # k
    imulq   %r9, %r14               # k*n
    addq    %r13, %r14              # + j
    movq    %rcx, %rbx
    leaq    (%rbx,%r14,8), %rbx     # &B[k][j]
    movsd   (%rbx), %xmm2           # B[k][j]

    # acc += A[k][i] * B[k][j]
    mulsd   %xmm2, %xmm1            # A[k][i]*B[k][j]
    addsd   %xmm1, %xmm0            # acc += ...

    incq    %r12
    jmp     .Lk_loop

.Lk_done:
    # Multiply acc by alpha
    mulsd   %xmm15, %xmm0           # alpha * acc

    # Store B[i][j] = result
    movq    %rcx, %rax
    leaq    (%rax,%r11,8), %rax
    movsd   %xmm0, (%rax)

    decq    %r10
    jmp     .Li_loop

.Lnext_col:
    incq    %r13
    jmp     .Lcol_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
