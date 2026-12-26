.globl jacobi2d
.p2align 4

jacobi2d:
    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    # Check if tsteps <= 0 or n <= 2
    test rdi, rdi
    jle .ret
    cmp rsi, 2
    jle .ret
    
    # Save callee-saved registers
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    sub rsp, 16
    
    # r12 = tsteps
    # r13 = n
    # rbx = A
    # r10 = B (will use as temporary)
    mov r12, rdi
    mov r13, rsi
    mov rbx, rdx
    mov r10, rcx
    
    # Precompute constants
    movsd xmm7, [.const_0p2]  # 0.2
    
.time_loop:
    # Inner loops: update B from A
    mov r8, 1               # i = 1
    
.i_loop_b:
    cmp r8, r13
    jge .swap_arrays
    
    mov r9, 1               # j = 1
    
.j_loop_b:
    cmp r9, r13
    jge .i_loop_b_next
    
    # Calculate index: i * n + j
    mov rax, r8
    imul rax, r13
    add rax, r9
    
    # Load center, left, right, down, up
    movsd xmm0, [rbx + rax*8]         # A[i*n+j]
    movsd xmm1, [rbx + rax*8 - 8]     # A[i*n+j-1]
    movsd xmm2, [rbx + rax*8 + 8]     # A[i*n+j+1]
    
    mov rax, r8
    imul rax, r13
    add rax, r9
    add rax, r13
    movsd xmm3, [rbx + rax*8]         # A[(i+1)*n+j]
    
    mov rax, r8
    imul rax, r13
    add rax, r9
    sub rax, r13
    movsd xmm4, [rbx + rax*8]         # A[(i-1)*n+j]
    
    # Sum = center + left + right + down + up
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    addsd xmm0, xmm3
    addsd xmm0, xmm4
    
    # Multiply by 0.2
    mulsd xmm0, xmm7
    
    # Store in B
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [r10 + rax*8], xmm0
    
    inc r9
    jmp .j_loop_b
    
.i_loop_b_next:
    inc r8
    jmp .i_loop_b
    
.swap_arrays:
    # Now update A from B
    mov r8, 1               # i = 1
    
.i_loop_a:
    cmp r8, r13
    jge .time_loop_next
    
    mov r9, 1               # j = 1
    
.j_loop_a:
    cmp r9, r13
    jge .i_loop_a_next
    
    # Calculate index: i * n + j
    mov rax, r8
    imul rax, r13
    add rax, r9
    
    # Load center, left, right, down, up from B
    movsd xmm0, [r10 + rax*8]         # B[i*n+j]
    movsd xmm1, [r10 + rax*8 - 8]     # B[i*n+j-1]
    movsd xmm2, [r10 + rax*8 + 8]     # B[i*n+j+1]
    
    mov rax, r8
    imul rax, r13
    add rax, r9
    add rax, r13
    movsd xmm3, [r10 + rax*8]         # B[(i+1)*n+j]
    
    mov rax, r8
    imul rax, r13
    add rax, r9
    sub rax, r13
    movsd xmm4, [r10 + rax*8]         # B[(i-1)*n+j]
    
    # Sum = center + left + right + down + up
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    addsd xmm0, xmm3
    addsd xmm0, xmm4
    
    # Multiply by 0.2
    mulsd xmm0, xmm7
    
    # Store in A
    mov rax, r8
    imul rax, r13
    add rax, r9
    movsd [rbx + rax*8], xmm0
    
    inc r9
    jmp .j_loop_a
    
.i_loop_a_next:
    inc r8
    jmp .i_loop_a
    
.time_loop_next:
    dec r12
    jnz .time_loop
    
    # Restore callee-saved registers
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    
.ret:
    ret

.section .rodata
.align 8
.const_0p2:
    .double 0.2
