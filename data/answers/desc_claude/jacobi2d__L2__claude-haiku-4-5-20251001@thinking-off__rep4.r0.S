.global jacobi2d
.text

jacobi2d:
    # Arguments:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    # Register allocation:
    # rdi = tsteps (counter)
    # rsi = n
    # rdx = A
    # rcx = B
    # r8 = i (row counter)
    # r9 = j (column counter)
    # r10 = n-2 (loop limit)
    # r11 = temporary
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Handle edge case: tsteps <= 0
    test rdi, rdi
    jle .exit
    
    # Handle edge case: n < 3
    cmp rsi, 3
    jl .exit
    
    mov r10, rsi
    sub r10, 2          # r10 = n - 2 (loop limit for interior)
    
.tstep_loop:
    # Inner loop: compute B from A
    mov r8, 1           # i = 1
    
.i_loop_b:
    cmp r8, r10
    jge .compute_a
    
    mov r9, 1           # j = 1
    
.j_loop_b:
    cmp r9, r10
    jge .next_i_b
    
    # Compute B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j])
    
    # Calculate indices:
    # A[i,j] = A + (i*n + j)*8
    
    mov r11, r8
    imul r11, rsi
    add r11, r9         # r11 = i*n + j
    shl r11, 3          # r11 *= 8
    
    movsd xmm0, [rdx + r11]  # A[i,j]
    
    # A[i,j-1]
    mov r12, r8
    imul r12, rsi
    add r12, r9
    sub r12, 1
    shl r12, 3
    movsd xmm1, [rdx + r12]
    addsd xmm0, xmm1
    
    # A[i,j+1]
    mov r12, r8
    imul r12, rsi
    add r12, r9
    add r12, 1
    shl r12, 3
    movsd xmm1, [rdx + r12]
    addsd xmm0, xmm1
    
    # A[i-1,j]
    mov r12, r8
    sub r12, 1
    imul r12, rsi
    add r12, r9
    shl r12, 3
    movsd xmm1, [rdx + r12]
    addsd xmm0, xmm1
    
    # A[i+1,j]
    mov r12, r8
    add r12, 1
    imul r12, rsi
    add r12, r9
    shl r12, 3
    movsd xmm1, [rdx + r12]
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, [.coeff]
    
    # Store in B[i,j]
    mov r11, r8
    imul r11, rsi
    add r11, r9
    shl r11, 3
    movsd [rcx + r11], xmm0
    
    inc r9
    jmp .j_loop_b
    
.next_i_b:
    inc r8
    jmp .i_loop_b
    
.compute_a:
    # Inner loop: compute A from B
    mov r8, 1           # i = 1
    
.i_loop_a:
    cmp r8, r10
    jge .next_tstep
    
    mov r9, 1           # j = 1
    
.j_loop_a:
    cmp r9, r10
    jge .next_i_a
    
    # Compute A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i-1,j] + B[i+1,j])
    
    mov r11, r8
    imul r11, rsi
    add r11, r9
    shl r11, 3
    
    movsd xmm0, [rcx + r11]  # B[i,j]
    
    # B[i,j-1]
    mov r12, r8
    imul r12, rsi
    add r12, r9
    sub r12, 1
    shl r12, 3
    movsd xmm1, [rcx + r12]
    addsd xmm0, xmm1
    
    # B[i,j+1]
    mov r12, r8
    imul r12, rsi
    add r12, r9
    add r12, 1
    shl r12, 3
    movsd xmm1, [rcx + r12]
    addsd xmm0, xmm1
    
    # B[i-1,j]
    mov r12, r8
    sub r12, 1
    imul r12, rsi
    add r12, r9
    shl r12, 3
    movsd xmm1, [rcx + r12]
    addsd xmm0, xmm1
    
    # B[i+1,j]
    mov r12, r8
    add r12, 1
    imul r12, rsi
    add r12, r9
    shl r12, 3
    movsd xmm1, [rcx + r12]
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, [.coeff]
    
    # Store in A[i,j]
    mov r11, r8
    imul r11, rsi
    add r11, r9
    shl r11, 3
    movsd [rdx + r11], xmm0
    
    inc r9
    jmp .j_loop_a
    
.next_i_a:
    inc r8
    jmp .i_loop_a
    
.next_tstep:
    dec rdi
    jnz .tstep_loop
    
.exit:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.rodata
.coeff:
    .double 0.2
