    .text
    .globl trmm
    .type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # System V x86-64:
    #   %rdi = m
    #   %rsi = n
    #   %xmm0 = alpha
    #   %rdx = A
    #   %rcx = B

    # We need to compute B = alpha * A^T * B
    # A is m x m unit lower triangular
    # B is m x n
    #
    # For each element B[i][j] (result):
    #   new_B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # Note: A is unit lower triangular, so A[i][i] = 1, and A[k][i] for k < i is 0.
    # A^T[i][k] = A[k][i], so for k >= i, A^T[i][k] = A[k][i].
    #
    # Row-major: A[k][i] is at A + k*m + i
    #            B[k][j] is at B + k*n + j

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # alpha is in %xmm0, save it
    movsd   %xmm0, -8(%rbp)

    # Loop over i from 0 to m-1
    movq    $0, %rax        # i = 0
.Li_loop:
    cmpq    %r12, %rax
    jge     .Ldone          # if i >= m, done

    # For row i of result, we compute:
    # new_B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]  for all j
    #
    # First, initialize the accumulator for this row of B with alpha * B[i][j]
    # since A[i][i] = 1.
    # Then for k from i+1 to m-1:
    #   acc[j] += A[k][i] * B[k][j]

    # Pointer to B[i][*]
    leaq    (,%rax,8), %rsi    # rsi = B + i * 8 (but we need i*n*8, wait)
    # Actually B is m x n row-major, so B[i][j] is at B + (i*n + j) * 8
    # Let's compute pointer to B[i][0]
    movq    %r15, %rsi
    imulq   %r13, %rax
    leaq    (,%rax,8), %rdx    # rdx = i * n * 8
    addq    %r15, %rdx         # rdx = B + i*n*8 = pointer to B[i][0]

    # Load alpha
    movsd   -8(%rbp), %xmm0

    # Initialize accumulators: acc[j] = alpha * B[i][j]
    # We'll process n doubles. Use SSE2 to load 2 at a time.
    # Let's use %xmm1-%xmm4 as accumulators, processing 4 at a time if possible.
    
    # Actually, let me restructure. For each i:
    #   Load B[i][0..n-1] and multiply by alpha to get initial acc
    #   Then for k = i+1 to m-1:
    #     Load A[k][i] (scalar)
    #     Load B[k][0..n-1] and multiply by A[k][i], add to acc
    #   Store acc back to B[i][0..n-1]

    # Let's process elements in groups of 4 using SSE2.
    # n might not be a multiple of 4, so handle remainder.

    # Pointer to B[i][0] is in %rdx
    # We need n doubles.

    # Let's use a loop over j in groups of 4
    # But we also have the k loop. Let's do:
    #   For each i:
    #     Clear accumulators for all j
    #     For k = i to m-1:
    #       a_val = (k==i) ? 1.0 : A[k*m+i]
    #       for j = 0 to n-1:
    #         acc[j] += a_val * B[k][j]
    #     For j = 0 to n-1:
    #       B[i][j] = alpha * acc[j]

    # This is cleaner but might be slower. Let me optimize a bit.

    # Actually, let me just do the straightforward computation.
    # For fixed i:
    #   acc = array of n doubles, initially 0
    #   for k = i to m-1:
    #     a_val = (k == i) ? 1.0 : A[k*m + i]
    #     B_ptr_k = B + k*n
    #     for j = 0 to n-1:
    #       acc[j] += a_val * B_ptr_k[j]
    #   B_i_ptr = B + i*n
    #   for j = 0 to n-1:
    #     B_i_ptr[j] = alpha * acc[j]

    # This requires storing acc somewhere. Since n is runtime, we can't easily allocate.
    # Alternative: do it in-place differently.

    # Let me try another approach: for fixed i, iterate k from i to m-1, and for each k,
    # accumulate into B[i][*]. But B[i][*] will be overwritten, so we need to be careful.
    # We can use a small stack-allocated buffer if n is small, but n is arbitrary.

    # Let me just do the naive triple loop with scalar operations first, then optimize.
    # Actually, let's use SSE2 vector operations where possible.

    # For fixed i:
    #   First, load B[i][0..n-1] into registers/stack, scale by... no wait.
    
    # Let me re-think. The result for row i is:
    #   result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
    
    # So we can:
    #   1. Start with B[i][j] as the initial value
    #   2. For k = i+1 to m-1:
    #        A_val = A[k*m + i]
    #        B[i][j] += A_val * B[k][j]  for all j
    #   3. Multiply B[i][*] by alpha

    # This works! And we can do step 2 with vector ops.

    # Step 1: B[i][*] already has the initial values (since A[i][i]=1)
    # Step 2: For k = i+1 to m-1:
    #   Load A[k*m+i] as a scalar double
    #   For each j: B[i][j] += A_val * B[k][j]
    # Step 3: Multiply B[i][*] by alpha

    # Let's implement this.

    # %rdx = pointer to B[i][0]
    # %r12 = m, %r13 = n, %r14 = A, %r15 = B

    # k loop: k from i+1 to m-1
    movq    %rax, %rcx
    addq    $1, %rcx
.Lk_loop:
    cmpq    %r12, %rcx
    jge     .Lk_done    # if k >= m, done with k loop

    # Load A[k*m + i]
    movq    %r14, %rax2
    imulq   %r12, %rcx
    addq    %rax, %rcx  # rcx = k*m + i
    leaq    (,%rcx,8), %rax2
    addq    %r14, %rax2  # rax2 = A + (k*m+i)*8
    movsd   (%rax2), %xmm1  # xmm1 = A[k][i]

    # Now for each j, B[i][j] += xmm1 * B[k][j]
    # B[k][j] is at B + (k*n+j)*8
    # B[i][j] is at B + (i*n+j)*8 = %rdx + j*8

    # Let's process j in groups of 4 using SSE2
    # B[k][0] is at B + k*n*8
    movq    %r15, %rax3
    imulq   %r13, %rcx
    leaq    (,%rcx,8), %rax3
    addq    %r15, %rax3  # rax3 = B + k*n*8

    # %rdx = B + i*n*8
    # %rax3 = B + k*n*8
    # %xmm1 = A[k][i]

    # We need to add (xmm1 * B[k][j]) to B[i][j] for all j
    # Process 4 at a time
    movq    %r13, %rdx2  # d = n (number of doubles)
    movq    $0, %r8     # offset
.Lj_inner:
    cmpq    $4, %rdx2
    jl      .Lj_remainder

    # Load 4 doubles from B[k][*]
    movupd  (%rax3,%r8), %xmm2
    movupd  16(%rax3,%r8), %xmm3

    # Multiply by A_val
    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3

    # Add to B[i][*]
    addupd  (%rdx,%r8), %xmm2
    addupd  16(%rdx,%r8), %xmm3

    # Store back to B[i][*]
    movupd  %xmm2, (%rdx,%r8)
    movupd  %xmm3, 16(%rdx,%r8)

    addq    $32, %r8
    subq    $4, %rdx2
    jmp     .Lj_inner

.Lj_remainder:
    # Handle remaining 1-3 doubles
    testq   %rdx2, %rdx2
    je      .Lj_done

    # Load one double
    movsd   (%rax3,%r8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdx,%r8), %xmm2
    movsd   %xmm2, (%rdx,%r8)
    addq    $8, %r8
    decq    %rdx2
    jne     .Lj_remainder

.Lj_done:
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    # Now multiply B[i][*] by alpha
    # %rdx = B + i*n*8
    # %r13 = n
    movsd   -8(%rbp), %xmm0  # load alpha

    movq    %r13, %rdx2  # d = n
    movq    $0, %r8     # offset
.Lscale_inner:
    cmpq    $4, %rdx2
    jl      .Lscale_remainder

    movupd  (%rdx,%r8), %xmm2
    movupd  16(%rdx,%r8), %xmm3
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    movupd  %xmm2, (%rdx,%r8)
    movupd  %xmm3, 16(%rdx,%r8)
    addq    $32, %r8
    subq    $4, %rdx2
    jmp     .Lscale_inner

.Lscale_remainder:
    testq   %rdx2, %rdx2
    je      .Lscale_done
    movsd   (%rdx,%r8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%r8)
    addq    $8, %r8
    decq    %rdx2
    jne     .Lscale_remainder

.Lscale_done:
    # Next i
    incq    %rax
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size trmm, .-trmm

