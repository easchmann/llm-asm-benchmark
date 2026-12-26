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

    # Load alpha into xmm0 and broadcast into ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute B row stride in elements: n
    # Since row-major, next row = B + n * 8 bytes
    # Compute B column stride too (1 element)

    # Main loop over rows of B (i from 0 to m-1)
    xorl %r9d, %r9d            # i = 0 (row index)

.row_loop:
    cmpq %rdi, %r9            # i < m ?
    jge .done

    # For each row i, we need to compute:
    # B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # (since A is unit lower triangular, transpose means we sum from k=i to m-1)

    # Initialize result row to 0
    # Use ymm1-ymm3 as accumulators (we'll process 4 elements at a time)
    xorl %r10d, %r10d          # j = 0 (column index for B)

.col_loop:
    cmpq %rsi, %r10            # j < n ?
    jge .col_done

    # Process 4 columns at a time
    movq $4, %r11              # elements per chunk

    # Check if we have at least 4 columns left
    movq %rsi, %rax
    subq %r10, %rax            # remaining = n - j
    cmpq $4, %rax
    jl .scalar_cols

    # Vectorized: process 4 columns
    vxorpd %ymm1, %ymm1, %ymm1  # sum1 = 0 (columns j..j+3)
    
    # k from i to m-1
    movq %r9, %r12             # k = i
.vector_k_loop:
    cmpq %rdi, %r12            # k < m ?
    jge .vector_k_done

    # Load A[k][i] (scalar, since A is m x m, column i, row k)
    # A[k][i] is at index k*m + i
    movq %rdi, %rax
    imulq %r12, %rax           # k*m
    addq %r9, %rax             # + i
    movq %rcx, %rbx
    movsd (%rbx,%rax,8), %xmm2 # A[k][i] in xmm2

    # Broadcast A[k][i] to ymm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][j..j+3]
    movq %r12, %rax
    imulq %rsi, %rax           # k*n
    addq %r10, %rax            # + j
    movq %r8, %rbx
    vmovupd (%rbx,%rax,8), %ymm3

    # Multiply and accumulate
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    incq %r12
    jmp .vector_k_loop

.vector_k_done:
    # Scale by alpha
    vmulpd %ymm0, %ymm1, %ymm1

    # Store back to B[i][j..j+3]
    movq %r9, %rax
    imulq %rsi, %rax           # i*n
    addq %r10, %rax            # + j
    movq %r8, %rbx
    vmovupd %ymm1, (%rbx,%rax,8)

    # Update j
    addq $4, %r10
    jmp .col_loop

.scalar_cols:
    # Process remaining columns (0 to 3)
    movq %rax, %r11            # how many columns left (1-3)
    cmpq $0, %r11
    je .col_done

    # Initialize scalar accumulator
    xorpd %xmm1, %xmm1         # sum = 0

    # k from i to m-1
    movq %r9, %r12             # k = i
.scalar_k_loop:
    cmpq %rdi, %r12            # k < m ?
    jge .scalar_k_done

    # Load A[k][i]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movq %rcx, %rbx
    movsd (%rbx,%rax,8), %xmm2

    # Load B[k][j] (just one element)
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movq %r8, %rbx
    movsd (%rbx,%rax,8), %xmm3

    # Multiply and accumulate
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

    incq %r12
    jmp .scalar_k_loop

.scalar_k_done:
    # Scale by alpha
    mulsd %xmm0, %xmm1

    # Store back
    movq %r9, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movq %r8, %rbx
    movsd %xmm1, (%rbx,%rax,8)

    incq %r10
    jmp .scalar_cols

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
