.globl trmm
.text

trmm:
    # Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m, rsi = n, rdx = alpha, rcx = A, r8 = B
    # We'll use:
    # r9  = i (row index for B)
    # r10 = j (column index for B)
    # r11 = k (loop index over rows of A/columns of A^T)
    # r12 = n (needed for stride calculations)
    # r13 = m (needed for stride calculations)
    # r14 = pointer to B row start
    # r15 = pointer to A column start

    # Store m and n in callee-saved registers
    movq %rdi, %r13           # r13 = m
    movq %rsi, %r12           # r12 = n

    # Broadcast alpha into ymm0
    vbroadcastsd %xmm0, %ymm0

    # Main loop over rows of B: for i in [0, m)
    xorl %r9d, %r9d           # i = 0

.row_loop:
    cmpq %r13, %r9
    jge .done

    # Compute B row start: B + i*n
    movq %r9, %rax
    imulq %r12, %rax          # i*n
    leaq (%r8,%rax,8), %r14   # r14 = &B[i][0]

    # Compute A column start: A + i (column i, first element at row 0)
    leaq (%rcx,%r9,8), %r15   # r15 = &A[0][i]

    # Column loop for B: for j in [0, n)
    xorl %r10d, %r10d         # j = 0

.col_loop:
    cmpq %r12, %r10
    jge .col_done

    # Process 4 columns at a time if possible
    movq %r12, %rax
    subq %r10, %rax           # remaining = n - j
    cmpq $4, %rax
    jl .scalar_cols

    # Vectorized: process 4 columns j..j+3
    vxorpd %ymm1, %ymm1, %ymm1  # sum (accumulator)

    # k loop: for k = i to m-1
    movq %r9, %r11            # k = i
.vector_k_loop:
    cmpq %r13, %r11
    jge .vector_k_done

    # Load A[k][i] = A[k*m + i] = A[(k - 0)*m + i] = A column i, row k
    # We have pointer r15 = &A[0][i], and we need to advance k*m*8 bytes
    movq %r11, %rax
    imulq %r13, %rax          # k*m
    leaq (%r15,%rax,8), %rbx  # rbx = &A[k][i]
    movsd (%rbx), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3] = B[k*n + j .. k*n + j+3]
    movq %r11, %rax
    imulq %r12, %rax          # k*n
    addq %r10, %rax           # + j
    leaq (%r8,%rax,8), %rbx   # rbx = &B[k][j]
    vmovupd (%rbx), %ymm3

    # sum += A[k][i] * B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    incq %r11
    jmp .vector_k_loop

.vector_k_done:
    # sum *= alpha
    vmulpd %ymm0, %ymm1, %ymm1

    # Store to B[i][j..j+3]
    movq %r10, %rax
    leaq (%r14,%rax,8), %rbx  # rbx = &B[i][j]
    vmovupd %ymm1, (%rbx)

    addq $4, %r10
    jmp .col_loop

.scalar_cols:
    # Process remaining 0..3 columns
    movq %rax, %r11           # remaining = n - j
    cmpq $0, %r11
    je .col_done

    # Loop over remaining columns
.scalar_col_inner:
    # sum = 0
    xorpd %xmm1, %xmm1

    # k = i
    movq %r9, %r12            # k = i (we can reuse r12 as temporary since n is in memory)

    # k loop
.scalar_k_loop:
    cmpq %r13, %r12
    jge .scalar_k_done

    # Load A[k][i]
    movq %r12, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rbx
    movsd (%rbx), %xmm2

    # Load B[k][j]
    movq %r12, %rax
    imulq %r12, %rax          # k*n (but r12 is no longer n! need to save n)
    addq %r10, %rax
    leaq (%r8,%rax,8), %rbx
    movsd (%rbx), %xmm3

    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

    incq %r12
    jmp .scalar_k_loop

.scalar_k_done:
    mulsd %xmm0, %xmm1

    # Store to B[i][j]
    movq %r10, %rax
    leaq (%r14,%rax,8), %rbx
    movsd %xmm1, (%rbx)

    incq %r10
    decq %r11
    jnz .scalar_col_inner

.col_done:
    incq %r9
    jmp .row_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
