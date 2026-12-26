.text
.global trmm
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # Arguments (System V AMD64 ABI):
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    #
    # Computes: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    # A: m x m unit lower triangular (row-major). Access A[k][i] for k > i.
    # B: m x n (row-major), input/output.
    # m, n >= 1. A and B do not overlap.
    #
    # Register assignment (callee-saved preserved):
    #   r13 = m, r14 = n, r15 = A, r12 = B
    #   rbp = i (outer loop index, m-1 down to 0)
    #   rbx = j (column index, step 4)
    #   r8  = ptr to B[k][j] (current k-row in B)
    #   r9  = ptr to B[i][j] (current i-row in B)
    #   r10 = ptr to A[k][i] (current element in column i of A)
    #   r11 = end ptr for A column i (A + m*m + i)
    #   ymm10 = broadcasted alpha
    #   ymm0  = B[i][j..j+3] / result
    #   ymm1  = accumulator for sum
    #   ymm2  = broadcasted A[k][i]
    #   ymm3  = B[k][j..j+3]

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # m
    movq    %rsi, %r14        # n
    movq    %rdx, %r15        # A
    movq    %rcx, %r12        # B
    vmovsd  %xmm0, %xmm10     # alpha
    vbroadcastsd %xmm10, %ymm10

    testq   %r13, %r13
    jle     .L_return         # m >= 1 per spec, but safe

    movq    %r13, %rbp
    decq    %rbp              # i = m - 1

.L_outer_loop:                # Loop i from m-1 down to 0
    # r9 = &B[i][0]
    leaq    (%r12,%rbp,8), %rax       # rax = B + i*8 (wrong stride)
    imulq   %r14, %rbp                # rbp = i * n (destroy i!)
    # Need i for A indexing. Save i.
    # Better: keep i in rbp, compute offsets with rax/rcx.

    # Let's restart register allocation for clarity in final code.
    # rbp = i.
    # r9 = B + i*n
    movq    %rbp, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r9        # r9 = &B[i][0]

    xorq    %rbx, %rbx                # j = 0

.L_col_loop:
    cmpq    %r14, %rbx
    jge     .L_next_i

    # Load B[i][j..j+3]
    vmovupd (%r9,%rbx,8), %ymm0

    # Accumulator = 0
    vxorpd  %ymm1, %ymm1, %ymm1

    # Setup k-loop pointers
    # r10 = &A[i+1][i] = A + (i+1)*m + i
    leaq    1(%rbp), %rax             # i+1
    imulq   %r13, %rax                # (i+1)*m
    addq    %rbp, %rax                # (i+1)*m + i
    leaq    (%r15,%rax,8), %r10       # r10 = &A[i+1][i]

    # r11 = &A[m][i] = A + m*m + i (end marker)
    movq    %r13, %rax
    imulq   %r13, %rax                # m*m
    addq    %rbp, %rax                # m*m + i
    leaq    (%r15,%rax,8), %r11       # r11 = end

    # r8 = &B[i+1][0] = B + (i+1)*n
    leaq    1(%rbp), %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r8        # r8 = &B[i+1][0]

.L_k_loop:
    cmpq    %r11, %r10
    jge     .L_k_loop_end

    # Broadcast A[k][i]
    vmovsd  (%r10), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm3

    # Accumulate: ymm1 += ymm2 * ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1

    # Next k
    addq    %r13, %r10                # r10 += m*8 (next row in A)
    addq    %r14, %r8                 # r8  += n*8 (next row in B)

    jmp     .L_k_loop

.L_k_loop_end:
    # ymm1 = sum_k A[k][i] * B[k][j..j+3]
    # Add B[i][j..j+3] (ymm0)
    vaddpd  %ymm0, %ymm1, %ymm1

    # Multiply by alpha
    vmulpd  %ymm10, %ymm1, %ymm1

    # Store to B[i][j..j+3]
    vmovupd %ymm1, (%r9,%rbx,8)

    # Next j chunk
    addq    $4, %rbx
    jmp     .L_col_loop

.L_next_i:
    testq   %rbp, %rbp
    jz      .L_return                 # i was 0, done
    decq    %rbp                      # i--
    jmp     .L_outer_loop

.L_return:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
