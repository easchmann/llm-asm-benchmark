.globl jacobi2d
jacobi2d:
    push %r12           # Save callee-saved r12
    
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    test %rdi, %rdi
    jz .done
    
    # Create 5.0 in xmm2 for division (dividing by 5 equals multiplying by 0.2)
    mov $5, %eax
    cvtsi2sd %eax, %xmm2
    
    mov %rdi, %r8        # r8 = tsteps counter
    
.timestep_loop:
    # First pass: update B from A
    mov $1, %r9          # r9 = i
    mov %rsi, %r10
    sub $2, %r10         # r10 = n - 2
    
.i_loop_B:
    cmp %r10, %r9
    jg .i_loop_A         # if i > n-2, go to A loop
    
    mov $1, %r11         # r11 = j
    
.j_loop_B:
    cmp %r10, %r11
    jg .next_i_B         # if j > n-2, go to next i
    
    # Calculate index for B[i][j]: rax = i*n + j
    mov %r9, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Compute sum: A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    movsd (%rdx,%rax,8), %xmm0              # A[i][j]
    addsd -8(%rdx,%rax,8), %xmm0            # A[i][j-1]
    addsd 8(%rdx,%rax,8), %xmm0             # A[i][j+1]
    
    # A[i-1][j] = A[(i-1)*n + j]
    mov %r9, %r12
    dec %r12
    imul %rsi, %r12
    add %r11, %r12
    addsd (%rdx,%r12,8), %xmm0
    
    # A[i+1][j] = A[(i+1)*n + j]
    mov %r9, %r12
    inc %r12
    imul %rsi, %r12
    add %r11, %r12
    addsd (%rdx,%r12,8), %xmm0
    
    # Divide by 5.0 (equivalent to multiply by 0.2)
    divsd %xmm2, %xmm0
    
    # Store in B[i][j]
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %r11
    jmp .j_loop_B
    
.next_i_B:
    inc %r9
    jmp .i_loop_B
    
.i_loop_A:
    # Second pass: update A from B
    mov $1, %r9          # r9 = i
    mov %rsi, %r10
    sub $2, %r10         # r10 = n - 2
    
.i_loop_A2:
    cmp %r10, %r9
    jg .timestep_done    # if i > n-2, done with this timestep
    
    mov $1, %r11         # r11 = j
    
.j_loop_A:
    cmp %r10, %r11
    jg .next_i_A         # if j > n-2, go to next i
    
    # Calculate index for A[i][j]: rax = i*n + j
    mov %r9, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Compute sum: B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]
    movsd (%rcx,%rax,8), %xmm0              # B[i][j]
    addsd -8(%rcx,%rax,8), %xmm0            # B[i][j-1]
    addsd 8(%rcx,%rax,8), %xmm0             # B[i][j+1]
    
    # B[i-1][j] = B[(i-1)*n + j]
    mov %r9, %r12
    dec %r12
    imul %rsi, %r12
    add %r11, %r12
    addsd (%rcx,%r12,8), %xmm0
    
    # B[i+1][j] = B[(i+1)*n + j]
    mov %r9, %r12
    inc %r12
    imul %rsi, %r12
    add %r11, %r12
    addsd (%rcx,%r12,8), %xmm0
    
    # Divide by 5.0 (equivalent to multiply by 0.2)
    divsd %xmm2, %xmm0
    
    # Store in A[i][j]
    movsd %xmm0, (%rdx,%rax,8)
    
    inc %r11
    jmp .j_loop_A
    
.next_i_A:
    inc %r9
    jmp .i_loop_A2
    
.timestep_done:
    dec %r8
    jnz .timestep_loop   # repeat for next timestep
    
.done:
    pop %r12            # Restore callee-saved r12
    ret
