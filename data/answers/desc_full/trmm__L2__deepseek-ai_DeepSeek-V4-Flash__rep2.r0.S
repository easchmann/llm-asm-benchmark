    .text
    .globl trmm
    .type trmm, @function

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
    subq    $24, %rsp

    # Save alpha and loop variables
    vmovsd  %xmm0, -24(%rbp)        # store alpha

    # m and n are >=1, so no empty loops

    # The key computation: B = alpha * A^T * B
    # Since A is unit lower triangular, A^T is unit upper triangular
    # We want: for each j in 0..n-1:
    #   for i in 0..m-1:
    #       sum = alpha * B[i][j]
    #       for k in i+1..m-1:
    #           sum += alpha * A[k][i] * B[k][j]
    #       B[i][j] = sum

    # To improve memory locality, we'll process each column of B at a time,
    # but we'll also vectorize the inner loop over i.

    # We'll treat B column-wise, but since B is row-major, elements of a column are m apart.
    # We'll keep a column pointer and increment by 1 after processing each column.

    # Let bp = &B[0][j] for current j
    # We'll loop over columns j = 0..n-1

    movq    %rcx, %r14              # r14 = column pointer (initially &B[0][0])

    # Save B base for later increments
    movq    %rcx, -32(%rbp)

    # Column loop
    xorl    %r15d, %r15d            # j = 0
.Lcolumn_loop:
    # Check if j >= n, then done
    cmpq    %rsi, %r15
    jge     .Ldone

    # For this column, we'll compute all rows in a vectorized manner.
    # We'll use AVX to process 4 rows at a time.
    # We'll do the algorithm:
    # For i from 0 to m-1:
    #   acc[i] = alpha * B[i][j]
    #   for k from i+1 to m-1:
    #       acc[i] = fma(alpha, A[k][i], acc[i]) *? Wait, careful:
    # Actually we do: sum = alpha*B[i][j] + sum_{k>i} alpha*A[k][i]*B[k][j]
    # That is: sum = alpha*(B[i][j] + sum_{k>i} A[k][i]*B[k][j])
    # Since A[k][i] is stored as A row-major: A[k][i] = A[k*m + i]
    # Because only lower part is stored, only k>i have valid values (actually A is unit lower,
    # so below diagonal only: index (k,i) with k>i is valid, and A[k][i] is stored.
    # But A is unit lower: diagonal is 1, which we ignore.

    # An efficient way: for each column j, we can do:
    # For i from m-1 down to 0:
    #   acc = alpha * B[i][j]
    #   for k from i+1 to m-1:
    #       acc = fma(alpha*A[k][i], B[k][j], acc)
    #   B[i][j] = acc
    # This is a backward substitution on the upper triangular system (A^T).

    # But we want to vectorize across multiple i. We'll process groups of 4 i's.
    # Since we need to use B[k][j] for k > i, and those are located later in the column,
    # we'll process from bottom to top.

    # We'll use pointer arithmetic: 
    # Let col_ptr = current column pointer (r14)
    # We'll work on the column in reverse order.

    # Save alpha scalar in a register for reuse
    vmovsd  -24(%rbp), %xmm5        # xmm5 = alpha

    # We'll have a loop over i from m-1 down to 0 in steps of 4.
    movq    %rdi, %r12              # r12 = m
    subq    $1, %r12                # i = m-1 (last index)
    # We'll process backwards.

    # To simplify, we'll compute for each i individually but with a small inner loop.
    # Since we have AVX2, we can fuse a few.

    # We'll do a scalar version for clarity, but vectorize the k loop over pairs? 
    # Actually, we can vectorize the k loop over groups of multiple i's, but the dependency is triangular.
    # Let's use a straightforward scalar loop per i, because the inner loop runs over k > i, 
    # and a vectorization across i would require gather/scatter or using the fact that 
    # for each k, we update multiple i's. That's complex.

    # So we'll do a per-row scalar version, but we can use FMA for the inner loop.
    # That's fine.

    movq    %r12, %r13              # r13 = i = m-1

.Lrow_loop:
    # Compute offset: B[i][j] = col_ptr + i*m? Wait, col_ptr points to B[0][j], so B[i][j] = col_ptr + i*m
    # Since col_ptr increments by 1 per column, but each column element is m doubles apart.
    # Actually, col_ptr points to the start of column j in row-major: B[0][j] is at B + j (since B is row-major with n columns).
    # Wait: B is m x n, row-major: B[i][j] = B[i*n + j]. So B[0][j] is at offset j.
    # So col_ptr = B + j. Then B[i][j] = col_ptr + i*n. That's not straightforward for stepping.
    # Better: we'll keep a column pointer to B, but we can also compute the base and use m and n.

    # Let's use an explicit offset: For column j, we process rows i.
    # Base address for row i, column j: B[i*n + j] = B_base + i*n + j.
    # We have B_base = rcx (original).

    # So we'll keep B_base in rcx (saved -32(%rbp) actually).
    movq    -32(%rbp), %rax         # rax = B_base

    # Compute current B[i][j] address
    # i in r13, n in rsi, j in r15
    movq    %r13, %r8               # r8 = i
    imulq   %rsi, %r8               # r8 = i*n
    addq    %r15, %r8               # r8 = i*n + j
    leaq    (%rax,%r8,8), %r9       # r9 = &B[i][j]

    # Load B[i][j] and multiply by alpha
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0     # xmm0 = alpha * B[i][j]

    # Inner loop over k = i+1 to m-1
    movq    %r13, %r10              # k = i+1
    addq    $1, %r10

.Linner:
    cmpq    %rdi, %r10              # k < m?
    jge     .Lend_inner

    # Compute A[k][i] = A[k*m + i] (since row-major m columns)
    movq    %r10, %r11              # r11 = k
    imulq   %rdi, %r11              # r11 = k*m
    addq    %r13, %r11              # r11 = k*m + i
    leaq    (%rdx,%r11,8), %r11     # r11 = &A[k][i]

    # Compute B[k][j] = B[k*n + j]
    movq    %r10, %r8               # r8 = k
    imulq   %rsi, %r8               # r8 = k*n
    addq    %r15, %r8               # r8 = k*n + j
    leaq    (%rax,%r8,8), %r8       # r8 = &B[k][j]

    # acc += alpha * A[k][i] * B[k][j]
    # Using FMA: acc = fma(alpha*A[k][i], B[k][j], acc)
    vmovsd  (%r11), %xmm1           # A[k][i]
    vmulsd  %xmm5, %xmm1, %xmm1     # alpha*A[k][i]
    vmovsd  (%r8), %xmm2            # B[k][j]
    vfmadd231sd %xmm2, %xmm1, %xmm0 # xmm0 += xmm1 * xmm2

    incq    %r10
    jmp     .Linner
.Lend_inner:

    # Store result back to B[i][j]
    vmovsd  %xmm0, (%r9)

    # Move to next i (decrement)
    decq    %r13
    jl      .Lrow_done               # if i < 0, done
    jmp     .Lrow_loop
.Lrow_done:

    # Move to next column
    incq    %r15
    # Update column pointer? Actually, we can just recompute addresses each time, but we can increment r14 by 1 (since B is row-major, column j is at base + j).
    # But we already use r15 for j, so we don't need r14.
    jmp     .Lcolumn_loop

.Ldone:
    # Restore registers and return
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
