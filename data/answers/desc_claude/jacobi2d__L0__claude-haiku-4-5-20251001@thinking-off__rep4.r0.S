.globl jacobi2d
.text
jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps <= 0
    test rdi, rdi
    jle .done
    
    # Check if n <= 2
    cmp rsi, 2
    jle .done
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi        # r12 = tsteps
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = B
    
    # Calculate coefficient 0.2 = 1/5
    movsd xmm15, [.coeff]
    
.tstep_loop:
    # First inner loop: compute B from A
    mov r8, 1           # i = 1
.loop1_i:
    cmp r8, r13
    jge .loop1_done
    dec r8, 1           # prepare for inner loop (will increment)
    
    mov r9, 1           # j = 1
.loop1_j:
    cmp r9, r13
    jge .loop1_j_done
    
    # Calculate B[i*n + j]
    # B[i*n + j] = 0.2 * (A[i*n + j] + A[i*n + j-1] + A[i*n + j+1] 
    #                      + A[(i+1)*n + j] + A[(i-1)*n + j])
    
    mov rax, r8
    imul rax, r13
    add rax, r9         # offset = i*n + j
    
    # Load A[i*n + j]
    movsd xmm0, [r14 + rax*8]
    
    # Load A[i*n + j-1]
    movsd xmm1, [r14 + rax*8 - 8]
    addsd xmm0, xmm1
    
    # Load A[i*n + j+1]
    movsd xmm1, [r14 + rax*8 + 8]
    addsd xmm0, xmm1
    
    # Load A[(i+1)*n + j]
    mov rbx, r8
    inc rbx
    imul rbx, r13
    add rbx, r9
    movsd xmm1, [r14 + rbx*8]
    addsd xmm0, xmm1
    
    # Load A[(i-1)*n + j]
    mov rbx, r8
    dec rbx
    imul rbx, r13
    add rbx, r9
    movsd xmm1, [r14 + rbx*8]
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, xmm15
    
    # Store B[i*n + j]
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [r15 + rax*8], xmm0
    
    inc r9
    jmp .loop1_j
    
.loop1_j_done:
    inc r8
    jmp .loop1_i
    
.loop1_done:
    # Second inner loop: compute A from B
    mov r8, 1           # i = 1
.loop2_i:
    cmp r8, r13
    jge .loop2_done
    dec r8, 1           # prepare for inner loop (will increment)
    
    mov r9, 1           # j = 1
.loop2_j:
    cmp r9, r13
    jge .loop2_j_done
    
    # Calculate A[i*n + j]
    # A[i*n + j] = 0.2 * (B[i*n + j] + B[i*n + j-1] + B[i*n + j+1]
    #                      + B[(i+1)*n + j] + B[(i-1)*n + j])
    
    mov rax, r8
    imul rax, r13
    add rax, r9         # offset = i*n + j
    
    # Load B[i*n + j]
    movsd xmm0, [r15 + rax*8]
    
    # Load B[i*n + j-1]
    movsd xmm1, [r15 + rax*8 - 8]
    addsd xmm0, xmm1
    
    # Load B[i*n + j+1]
    movsd xmm1, [r15 + rax*8 + 8]
    addsd xmm0, xmm1
    
    # Load B[(i+1)*n + j]
    mov rbx, r8
    inc rbx
    imul rbx, r13
    add rbx, r9
    movsd xmm1, [r15 + rbx*8]
    addsd xmm0, xmm1
    
    # Load B[(i-1)*n + j]
    mov rbx, r8
    dec rbx
    imul rbx, r13
    add rbx, r9
    movsd xmm1, [r15 + rbx*8]
    addsd xmm0, xmm1
    
    # Multiply by 0.2
    mulsd xmm0, xmm15
    
    # Store A[i*n + j]
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [r14 + rax*8], xmm0
    
    inc r9
    jmp .loop2_j
    
.loop2_j_done:
    inc r8
    jmp .loop2_i
    
.loop2_done:
    dec r12
    jnz .tstep_loop
    
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    
.done:
    ret

.data
.coeff: .double 0.2
