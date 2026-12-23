# syrk: compute C = alpha * A * A^T + beta * C on the lower triangle
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V calling convention (x86-64 Linux):
#   rdi = n
#   rsi = m
#   rdx = alpha (as bits in low 64)
#   rcx = beta  (as bits in low 64)
#   r8  = C
#   r9  = A
#
# C is n x n row-major, A is n x m row-major.
# Only lower triangle (including diagonal) of C is updated.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    pushq   %rdi
    pushq   %rsi
    pushq   %rdx
    pushq   %rcx
    pushq   %r8
    pushq   %r9
    subq    $0, %rsp   # align stack if needed (all regs saved, stack is 10*8=80 bytes)

    # Restore arguments
    movq    80(%rsp), %r9      # A
    movq    72(%rsp), %r8      # C
    movq    64(%rsp), %rcx     # beta
    movq    56(%rsp), %rdx     # alpha
    movq    48(%rsp), %rsi     # m
    movq    40(%rsp), %rdi     # n

    # Load alpha and beta into XMM registers
    # alpha is in rdx (low 64 bits are the double), beta in rcx
    movq    %rdx, %xmm0        # xmm0 = alpha
    movq    %rcx, %xmm1        # xmm1 = beta
    # Save them in callee-saved-ish way; but XMM callee-saved regs (xmm6-15) are reserved.
    # Use xmm6 = alpha, xmm7 = beta to keep them across loops.
    movaps  %xmm0, %xmm6       # xmm6 = alpha
    movaps  %xmm1, %xmm7       # xmm7 = beta

    # r12 = n
    movq    %rdi, %r12
    # r13 = m
    movq    %rsi, %r13
    # r14 = C pointer
    movq    %r8, %r14
    # r15 = A pointer
    movq    %r9, %r15

    # Outer loop: for i = 0 to n-1
    # We'll use rax as i
    xorq    %rax, %rax
    cmpq    %rax, %r12
    jle     .Ldone

.Louter_loop:
    # i = rax
    # For row i of A: A[i*m + 0 ... i*m + m-1]
    # For row i of C: C[i*n + 0 ... i*n + n-1], but we only update columns j <= i
    #
    # We need to compute for each j in [0, i]:
    #   C[i][j] = alpha * dot(A[i], A[j]) + beta * C[i][j]
    #
    # Strategy: for each i, we compute the dot products for j = 0, 1, ..., i
    # This is O(n * m * i) which is fine.
    #
    # But we can do better: iterate j from 0 to i, and for each j compute dot product
    # of row i and row j of A, then update C[i][j].
    #
    # Let's iterate j from 0 to i.
    # r11 = j
    xorq    %r11, %r11
    cmpq    %r11, %rax
    jle     .Lnext_i

.Linner_loop:
    # j = r11
    # Compute dot product of A row i and A row j over m elements
    # A row i starts at r15 + rax * r13 * 8
    # A row j starts at r15 + r11 * r13 * 8

    # Compute base pointers
    imulq   %r13, %rax, %rbx     # rbx = i * m
    imulq   %r13, %r11, %r10     # r10 = j * m

    movq    %r15, %rcx           # rcx = A + i*m
    shlq    $3, %rcx
    addq    %r15, %rcx

    movq    %r15, %r8            # r8 = A + j*m  (reusing r8 temporarily)
    shlq    $3, %r8
    addq    %r15, %r8

    # Now compute dot product of rcx and r8 over m elements
    # Using scalar accumulation for simplicity (could vectorize with AVX)
    # But let's use AVX2 for better performance.
    # m is runtime, so we need a loop.

    # Accumulator: use xmm2 for scalar double accumulation
    pxor    %xmm2, %xmm2
    pxor    %xmm3, %xmm3

    # Number of elements = m (r13)
    movq    %r13, %rdx
    # Loop over m elements
    # Use a simple loop: for k = 0 to m-1: acc += A[i][k] * A[j][k]
    # We can vectorize: process 4 doubles at a time with AVX2

    # Check if we can use AVX2 (assume yes per problem statement)
    # Process in chunks of 4 doubles (32 bytes)

    # Let's do a straightforward loop with scalar multiply-add for clarity
    # Actually, let's use a simple unrolled loop for m elements.

    # For simplicity and correctness, use a scalar loop:
    # for k = 0; k < m; k++:
    #   xmm2 += [rcx + k*8] * [r8 + k*8]

    # We'll use a loop counter
    # rdx = m
    testq   %rdx, %rdx
    jle     .Ldot_done

    # Use a simple loop
    # Since we're already in a tight loop, keep it simple
    # Actually, let me use a small unroll or just a plain loop

    # Plain loop for dot product:
    movq    %rdx, %rbx           # rbx = k counter
    jmp     .Ldot_loop

.Ldot_loop:
    # Load A[i][k] and A[j][k]
    movsd   (%rcx,%rbx,8), %xmm4
    movsd   (%r8,%rbx,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    decq    %rbx
    jne     .Ldot_loop

.Ldot_done:
    # xmm2 = dot product
    # Now compute: C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at r14 + (i*n + j)*8 = r14 + (rax*r12 + r11)*8

    imulq   %r12, %rax, %rbx     # rbx = i * n
    addq    %r11, %rbx           # rbx = i*n + j
    shlq    $3, %rbx
    addq    %r14, %rbx           # rbx = &C[i][j]

    # Load C[i][j]
    movsd   (%rbx), %xmm4

    # alpha * dot
    mulsd   %xmm6, %xmm2         # xmm2 = alpha * dot

    # beta * C[i][j]
    mulsd   %xmm7, %xmm4         # xmm4 = beta * C[i][j]

    # result = alpha * dot + beta * C
    addsd   %xmm4, %xmm2

    # Store back
    movsd   %xmm2, (%rbx)

    # Next j
    incq    %r11
    cmpq    %r11, %rax
    jle     .Linner_loop

.Lnext_i:
    incq    %rax
    cmpq    %rax, %r12
    jl      .Louter_loop

.Ldone:
    addq    $80, %rsp
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size syrk, .-syrk
