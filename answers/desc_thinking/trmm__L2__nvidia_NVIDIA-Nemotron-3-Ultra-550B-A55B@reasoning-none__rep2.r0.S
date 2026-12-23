.section .text
.align 16
.globl trmm
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # Arguments:
    #   %rdi = m
    #   %rsi = n
    #   %rdx = alpha (not used, double passed in xmm0)
    #   %rcx = A
    #   %r8  = B
    #   %xmm0 = alpha

    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # m
    movq    %rsi, %r15        # n
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # B
    vmovsd  %xmm0, %xmm7      # alpha (keep in xmm7)

    # Pointers to current rows
    movq    %r13, %r14        # B_ptr = B (row 0)
    movq    %r12, %rbx        # A_ptr = A (row 0)

    # Initialize all rows of B: B[i][j] *= alpha
    xorq    %rdi, %rdi        # i = 0
.L_init_rows:
    cmpq    %rbp, %rdi
    jge     .L_main_loop

    movq    %r14, %rsi        # dst = B_ptr
    movq    %r15, %rcx        # n
    vbroadcastsd %xmm7, %ymm0 # ymm0 = [alpha, alpha, alpha, alpha]
    testq   %rcx, %rcx
    jz      .L_init_next_row

    # Vectorized initialization (4 doubles per iteration)
    xorq    %rax, %rax
.L_init_vec:
    cmpq    %rcx, %rax
    jae     .L_init_scalar
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .L_init_vec

.L_init_scalar:
    # Handle remaining elements (n % 4)
    leaq    (%rsi,%rax,8), %rsi
    subq    %rax, %rcx
    jz      .L_init_next_row
.L_init_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_init_scalar_loop

.L_init_next_row:
    addq    %rbp, %r14        # B_ptr += m (next row, lda = m)
    incq    %rdi
    jmp     .L_init_rows

.L_main_loop:
    # Main computation: for k = 0 to m-1
    xorq    %rdi, %rdi        # k = 0
    movq    %r12, %rbx        # A_ptr = A (row 0)
.L_k_loop:
    cmpq    %rbp, %rdi
    jge     .L_done

    # Load A[k][k] (diagonal) - unit triangular, so value is 1.0
    # We don't need to load it, just use alpha directly for diagonal update
    # But we still need to process column k of B with diagonal = 1
    # For i = k: B[k][j] += A[k][k] * B[k][j] = B[k][j] (since A[k][k]=1)
    # But B[k][j] was already scaled by alpha. The formula is B = alpha * A^T * B
    # So for row k of A^T (column k of A): B[k] += sum_{i<k} A[i][k]*B[i] + 1*B[k]
    # Wait, algorithm: B_out = alpha * A^T * B_in
    # We already did B = alpha * B_in
    # Now we need to add alpha * (A^T - I) * B_in? No.
    # Standard TRMM: B := alpha * op(A) * B
    # Here op(A) = A^T, A is unit lower triangular.
    # So B_out[j] = alpha * sum_i A^T[i][j] * B_in[i] = alpha * sum_i A[j][i] * B_in[i]
    # Since A is lower triangular, A[j][i] = 0 for i > j.
    # A[j][j] = 1.
    # So B_out[j] = alpha * ( B_in[j] + sum_{i=0}^{j-1} A[j][i] * B_in[i] )
    # We initialized B = alpha * B_in.
    # Now for each k (column of A, row of A^T), we need to add alpha * A[j][k] * B_in[k] to B[j] for j > k.
    # But B[k] currently holds alpha * B_in[k].
    # So for each k, we read A[j][k] for j = k+1 .. m-1, and do B[j] += A[j][k] * B[k].
    # Because B[k] = alpha * B_in[k], and we want to add alpha * A[j][k] * B_in[k] = A[j][k] * B[k].
    # So the update is: for j = k+1 to m-1: B[j] += A[j][k] * B[k].

    # Load B[k] row (source row)
    movq    %r13, %rsi
    leaq    (%rsi,%rdi,8), %rsi   # B + k * m? Wait, B is m x n, row-major, lda = m.
    # Element (k, j) is at B[k*m + j]. So row k starts at B + k*m*8 bytes.
    # But %r13 is B base. Row k is at %r13 + %rdi * %rbp * 8? No.
    # m is in %rbp. Row k starts at B + k * m * sizeof(double).
    movq    %rbp, %rax
    imulq   %rdi, %rax            # rax = k * m
    leaq    (%r13,%rax,8), %rsi   # rsi = &B[k][0]

    # Process row k of B (source) to update rows j > k
    # A is lower triangular, row-major. A[j][k] for j > k is at A[j*m + k].
    # For fixed k, we iterate j = k+1 .. m-1.
    # A_ptr for column k: starts at A[(k+1)*m + k] = A + (k+1)*m + k
    movq    %rdi, %rax
    incq    %rax                  # j = k+1
    imulq   %rbp, %rax            # j * m
    addq    %rdi, %rax            # + k
    leaq    (%r12,%rax,8), %rdx   # rdx = &A[j][k] for j=k+1

    # Loop over j = k+1 to m-1
    movq    %rdi, %rcx
    incq    %rcx                  # j = k+1
.L_j_loop:
    cmpq    %rbp, %rcx
    jge     .L_next_k

    # Load A[j][k] (scalar)
    vmovsd  (%rdx), %xmm1         # xmm1 = A[j][k]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [A[j][k], A[j][k], A[j][k], A[j][k]]

    # Destination row B[j]
    movq    %rbp, %rax
    imulq   %rcx, %rax            # j * m
    leaq    (%r13,%rax,8), %rdi   # rdi = &B[j][0]

    # Vectorized update: B[j] += A[j][k] * B[k] (4 doubles at a time)
    movq    %r15, %rax            # n
    xorq    %r8, %r8              # col = 0
.L_vec_update:
    cmpq    %rax, %r8
    jae     .L_scalar_update
    vmovupd (%rsi,%r8,8), %ymm2   # load 4 elements of B[k]
    vmulpd  %ymm1, %ymm2, %ymm2   # A[j][k] * B[k]
    vmovupd (%rdi,%r8,8), %ymm3   # load 4 elements of B[j]
    vaddpd  %ymm2, %ymm3, %ymm3   # B[j] += ...
    vmovupd %ymm3, (%rdi,%r8,8)   # store
    addq    $4, %r8
    jmp     .L_vec_update

.L_scalar_update:
    # Remaining columns
    subq    %r8, %rax             # rax = n - col
    jz      .L_next_j
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdi,%r8,8), %rdi
.L_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .L_scalar_loop

.L_next_j:
    addq    %rbp, %rdx            # Next A[j][k]: move to next row (m elements)
    incq    %rcx
    jmp     .L_j_loop

.L_next_k:
    incq    %rdi
    jmp     .L_k_loop

.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
