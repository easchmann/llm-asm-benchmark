.text
.globl atax

atax:
    # Arguments (System V AMD64 ABI):
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double *) - matrix, row-major
    # rcx = x (const double *) - vector of length n
    # r8 = y (double *) - vector of length n, output
    # r9 = tmp (double *) - vector of length m, scratch
    
    # Save r12 (callee-saved register)
    pushq %r12
    
    # Precompute n*8 for efficient address calculations
    movq %rsi, %r12
    shlq $3, %r12          # r12 = n * 8 (size of one row in bytes)
    
    # Step 1: Compute tmp = A * x
    # For i = 0 to m-1:
    #   tmp[i] = sum(A[i*n + j] * x[j] for j=0..n-1)
    
    xorq %r10, %r10        # i = 0 (row counter)
    
.L_tmp_i_loop:
    cmpq %rdi, %r10        # if i >= m, proceed to step 2
    jge .L_compute_y
    
    xorpd %xmm0, %xmm0   # accumulator = 0.0
    
    # Calculate base address for row i: A + i*n*8
    movq %r10, %rax
    imulq %r12, %rax       # rax = i * n * 8
    addq %rdx, %rax        # rax = &A[i*n]
    
    xorq %r11, %r11        # j = 0 (column counter)
    
.L_tmp_j_loop:
    cmpq %rsi, %r11        # if j >= n, store and move to next row
    jge .L_tmp_store
    
    movsd (%rax,%r11,8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%rcx,%r11,8), %xmm2   # xmm2 = x[j]
    mulsd %xmm2, %xmm1            # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0            # accumulator += product
    
    incq %r11
    jmp .L_tmp_j_loop
    
.L_tmp_store:
    movsd %xmm0, (%r9,%r10,8)   # tmp[i] = accumulator
    incq %r10
    jmp .L_tmp_i_loop
    
.L_compute_y:
    # Step 2: Compute y = A^T * tmp
    # For j = 0 to n-1:
    #   y[j] = sum(A[i*n + j] * tmp[i] for i=0..m-1)
    
    xorq %r11, %r11        # j = 0 (column counter)
    
.L_y_j_loop:
    cmpq %rsi, %r11        # if j >= n, done
    jge .L_done
    
    xorpd %xmm0, %xmm0   # accumulator = 0.0
    
    xorq %r10, %r10        # i = 0 (row counter)
    
.L_y_i_loop:
    cmpq %rdi, %r10        # if i >= m, store and move to next column
    jge .L_y_store
    
    # Calculate base address for row i: A + i*n*8
    movq %r10, %rax
    imulq %r12, %rax       # rax = i * n * 8
    addq %rdx, %rax        # rax = &A[i*n]
    
    movsd (%rax,%r11,8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r9,%r10,8), %xmm2    # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1            # xmm1 = A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0            # accumulator += product
    
    incq %r10
    jmp .L_y_i_loop
    
.L_y_store:
    movsd %xmm0, (%r8,%r11,8)   # y[j] = accumulator
    incq %r11
    jmp .L_y_j_loop
    
.L_done:
    # Restore r12 (callee-saved register)
    popq %r12
    ret
