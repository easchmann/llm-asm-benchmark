    .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq    %rdi, %r14           # r14 = i (outer loop counter)
    movq    %rsi, %rbp           # rbp = m (inner loop bound)
    movq    %rdx, %r13           # r13 = C pointer (will keep base for now)
    movq    %rcx, %r12           # r12 = A pointer

    # Save alpha and beta in xmm registers for later use
    # We'll use xmm8 = alpha, xmm9 = beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Precompute alpha broadcast in ymm for vector ops
    vbroadcastsd %xmm8, %ymm10   # ymm10 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm9, %ymm11   # ymm11 = {beta, beta, beta, beta} (unused but ready)

    # Ensure n >= 1 (given), so we can just loop
    xorq    %r15, %r15           # i = 0

    # r14 will be used as a temp for row stride calculations
    # We'll keep n in rbx for safe keeping
    movq    %rdi, %rbx           # rbx = n

.outer_loop:
    cmpq    %rbx, %r15           # if i >= n, done
    jge     .done

    # Compute A row i: A + i*m*8
    movq    %r15, %rax           # rax = i
    imulq   %rbp, %rax           # rax = i * m
    leaq    (%r12,%rax,8), %r13  # r13 = &A[i][0]

    # Compute C row i: C + i*n*8
    movq    %r15, %rax           # rax = i
    imulq   %rbx, %rax           # rax = i * n
    movq    %rdx, %rcx           # rcx = C base (rdx still has C)
    leaq    (%rcx,%rax,8), %r14  # r14 = &C[i][0]

    # j loop: for j = 0 to i (inclusive)
    xorq    %rsi, %rsi           # j = 0

.middle_loop:
    cmpq    %r15, %rsi           # if j > i, exit middle loop
    jg      .next_i

    # Compute A row j: A + j*m*8
    movq    %rsi, %rax           # rax = j
    imulq   %rbp, %rax           # rax = j * m
    leaq    (%r12,%rax,8), %rdi  # rdi = &A[j][0]

    # Now r13 = &A[i][0], rdi = &A[j][0]
    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # Use vector (4 doubles) accumulation

    # initialize vector accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Determine vector loop bound: k_vec_end = (m & ~3)
    movq    %rbp, %rax           # rax = m
    andq    $-4, %rax            # rax = m - (m%4)
    xorq    %r8, %r8             # k = 0

    # Check if vector loop should run
    testq   %rax, %rax
    jz      .skip_vector

.vector_loop:
    # Load 4 doubles from A[i][k] and A[j][k]
    vmovupd (%r13,%r8,8), %ymm1   # ymm1 = A[i][k..k+3]
    vmovupd (%rdi,%r8,8), %ymm2   # ymm2 = A[j][k..k+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += ymm1 * ymm2
    addq    $4, %r8
    cmpq    %rax, %r8
    jl      .vector_loop

.skip_vector:
    # Horizontal sum of ymm0 -> scalar
    vextractf128 $1, %ymm0, %xmm1  # high 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # low + high (2 doubles)
    vpermilpd $1, %xmm0, %xmm1     # swap
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0[0] = sum of 4

    # Handle remainder (m mod 4) scalar
    movq    %rbp, %rax
    andq    $3, %rax               # rem = m%4
    xorq    %r9, %r9               # k_rem = 0

    # Note: r8 already at vector_end
    movq    %r8, %r9               # r9 = k_vec_end

.remainder_loop:
    cmpq    %rax, %r9
    jge     .remainder_done

    # load scalar A[i][k] * A[j][k] and add
    movsd   (%r13,%r9,8), %xmm1
    movsd   (%rdi,%r9,8), %xmm2
    mulsd   %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .remainder_loop

.remainder_done:
    # Now xmm0 = total dot product sum (before alpha)
    # Multiply by alpha
    vmulsd  %xmm8, %xmm0, %xmm0    # xmm0 = alpha * dot

    # Load C[i][j]
    movq    %r14, %rcx             # rcx = &C[i][0]
    movq    %rsi, %rax             # rax = j
    movsd   (%rcx,%rax,8), %xmm2   # xmm2 = C[i][j]

    # Compute beta * C[i][j]
    vmulsd  %xmm9, %xmm2, %xmm3    # xmm3 = beta * C[i][j]

    # result = alpha*dot + beta*C
    vaddsd  %xmm3, %xmm0, %xmm0

    # Store back
    movq    %r14, %rcx
    movq    %rsi, %rax
    movsd   %xmm0, (%rcx,%rax,8)

    # Increment j
    incq    %rsi
    jmp     .middle_loop

.next_i:
    # Increment i
    incq    %r15
    jmp     .outer_loop

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size syrk, .-syrk
