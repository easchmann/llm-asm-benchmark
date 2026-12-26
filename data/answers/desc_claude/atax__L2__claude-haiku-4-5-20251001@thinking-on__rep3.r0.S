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
    push r12
    
    # Precompute n*8 for efficient address calculations
    mov r12, rsi
    shl r12, 3          # r12 = n * 8 (size of one row in bytes)
    
    # Step 1: Compute tmp = A * x
    # For i = 0 to m-1:
    #   tmp[i] = sum(A[i*n + j] * x[j] for j=0..n-1)
    
    xor r10, r10        # i = 0 (row counter)
    
.L_tmp_i_loop:
    cmp r10, rdi        # if i >= m, proceed to step 2
    jge .L_compute_y
    
    xorpd xmm0, xmm0   # accumulator = 0.0
    
    # Calculate base address for row i: A + i*n*8
    mov rax, r10
    imul rax, r12       # rax = i * n * 8
    add rax, rdx        # rax = &A[i*n]
    
    xor r11, r11        # j = 0 (column counter)
    
.L_tmp_j_loop:
    cmp r11, rsi        # if j >= n, store and move to next row
    jge .L_tmp_store
    
    movsd xmm1, [rax + r11*8]   # xmm1 = A[i*n + j]
    movsd xmm2, [rcx + r11*8]   # xmm2 = x[j]
    mulsd xmm1, xmm2            # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1            # accumulator += product
    
    inc r11
    jmp .L_tmp_j_loop
    
.L_tmp_store:
    movsd [r9 + r10*8], xmm0   # tmp[i] = accumulator
    inc r10
    jmp .L_tmp_i_loop
    
.L_compute_y:
    # Step 2: Compute y = A^T * tmp
    # For j = 0 to n-1:
    #   y[j] = sum(A[i*n + j] * tmp[i] for i=0..m-1)
    
    xor r11, r11        # j = 0 (column counter)
    
.L_y_j_loop:
    cmp r11, rsi        # if j >= n, done
    jge .L_done
    
    xorpd xmm0, xmm0   # accumulator = 0.0
    
    xor r10, r10        # i = 0 (row counter)
    
.L_y_i_loop:
    cmp r10, rdi        # if i >= m, store and move to next column
    jge .L_y_store
    
    # Calculate base address for row i: A + i*n*8
    mov rax, r10
    imul rax, r12       # rax = i * n * 8
    add rax, rdx        # rax = &A[i*n]
    
    movsd xmm1, [rax + r11*8]   # xmm1 = A[i*n + j]
    movsd xmm2, [r9 + r10*8]    # xmm2 = tmp[i]
    mulsd xmm1, xmm2            # xmm1 = A[i*n + j] * tmp[i]
    addsd xmm0, xmm1            # accumulator += product
    
    inc r10
    jmp .L_y_i_loop
    
.L_y_store:
    movsd [r8 + r11*8], xmm0   # y[j] = accumulator
    inc r11
    jmp .L_y_j_loop
    
.L_done:
    # Restore r12 (callee-saved register)
    pop r12
    ret
