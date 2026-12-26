# Cholesky decomposition of a symmetric positive definite matrix
# long cholesky(long n, double *A)
# System V AMD64 ABI: n in rdi, A in rsi
# Returns 0 on success, k+1 if the leading (k+1)x(k+1) submatrix is not PD.

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: %rdi = n, %rsi = A
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A (base pointer)

    # Check n == 0 (shouldn't happen per spec, but handle gracefully)
    cmpq    $0, %r12
    je      .Lsuccess

    # We'll iterate column j from 0 to n-1
    # For each j:
    #   1. Compute sum of squares of A[i][j] for i > j, subtract from A[j][j]
    #   2. Check if A[j][j] <= 0, if so return j+1
    #   3. sqrt(A[j][j]) -> L[j][j]
    #   4. For i > j: A[i][j] /= L[j][j]

    xorq    %r14, %r14      # r14 = j (column index), start at 0

.Lloop_j:
    cmpq    %r12, %r14
    je      .Lsuccess

    # j = r14
    # Step 1: Compute sum of A[i][j]^2 for i from j+1 to n-1
    # First, get A[j][j]
    # Address of A[j][j] = A + (j * n + j) * 8 = A + j * (n + 1) * 8

    movq    %r14, %r15
    imulq   %r12, %r15      # r15 = j * n
    addq    %r14, %r15      # r15 = j * n + j
    leaq    (, %r15, 8), %r15  # r15 = (j*n + j) * 8
    leaq    (%r13, %r15), %r15 # r15 = &A[j][j]

    movsd   (%r15), %xmm0   # xmm0 = A[j][j]

    # Sum of squares for i = j+1 to n-1
    # Initialize sum to 0
    xorpd   %xmm1, %xmm1    # xmm1 = sum = 0.0

    # If j+1 >= n, skip the sum loop
    cmpq    %r12, %r14
    je      .Lafter_sum      # if j == n-1, no elements below

    # i starts at j+1
    leaq    1(%r14), %r15   # r15 = i = j+1

.Lsum_loop:
    cmpq    %r12, %r15
    je      .Lafter_sum

    # Compute address of A[i][j] = A + (i * n + j) * 8
    movq    %r15, %rbx
    imulq   %r12, %rbx      # rbx = i * n
    addq    %r14, %rbx      # rbx = i * n + j
    leaq    (, %rbx, 8), %rbx  # rbx = (i*n + j) * 8
    leaq    (%r13, %rbx), %rbx # rbx = &A[i][j]

    movsd   (%rbx), %xmm2   # xmm2 = A[i][j]
    mulsd   %xmm2, %xmm2    # xmm2 = A[i][j]^2
    addsd   %xmm2, %xmm1    # xmm1 += A[i][j]^2

    incq    %r15            # i++
    jmp     .Lsum_loop

.Lafter_sum:
    # Subtract sum from A[j][j]
    subsd   %xmm1, %xmm0    # xmm0 = A[j][j] - sum

    # Check if result <= 0 (not positive definite)
    # We need to check if xmm0 <= 0.0
    # Use ucomisd to compare with 0.0
    movsd   $0.0, %xmm3     # load 0.0 into xmm3
    ucomisd %xmm3, %xmm0    # compare xmm0 with xmm3 (0.0)
    ja      .Lpositive      # if xmm0 > 0.0 (CF=0, ZF=0, PF=0), OK
    # If xmm0 <= 0 or NaN, return j+1
    leaq    1(%r14), %rax   # rax = j + 1
    jmp     .Lreturn

.Lpositive:
    # Store back A[j][j] = sqrt(A[j][j])
    sqrtsd  %xmm0, %xmm0    # xmm0 = sqrt(A[j][j]) = L[j][j]
    # Re-compute address of A[j][j]
    movq    %r14, %r15
    imulq   %r12, %r15      # r15 = j * n
    addq    %r14, %r15      # r15 = j * n + j
    leaq    (, %r15, 8), %r15  # r15 = (j*n + j) * 8
    leaq    (%r13, %r15), %r15 # r15 = &A[j][j]
    movsd   %xmm0, (%r15)   # A[j][j] = L[j][j]

    # Step 4: For i from j+1 to n-1: A[i][j] /= L[j][j]
    cmpq    %r12, %r14
    je      .Lnext_j

    leaq    1(%r14), %r15   # r15 = i = j+1

.Ldiv_loop:
    cmpq    %r12, %r15
    je      .Lnext_j

    # Compute address of A[i][j] = A + (i * n + j) * 8
    movq    %r15, %rbx
    imulq   %r12, %rbx      # rbx = i * n
    addq    %r14, %rbx      # rbx = i * n + j
    leaq    (, %rbx, 8), %rbx  # rbx = (i*n + j) * 8
    leaq    (%r13, %rbx), %rbx # rbx = &A[i][j]

    movsd   (%rbx), %xmm2   # xmm2 = A[i][j]
    divsd   %xmm0, %xmm2    # xmm2 = A[i][j] / L[j][j]
    movsd   %xmm2, (%rbx)   # A[i][j] = L[i][j]

    incq    %r15            # i++
    jmp     .Ldiv_loop

.Lnext_j:
    incq    %r14            # j++
    jmp     .Lloop_j

.Lsuccess:
    xorl    %eax, %eax      # return 0

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cholesky, .-cholesky
