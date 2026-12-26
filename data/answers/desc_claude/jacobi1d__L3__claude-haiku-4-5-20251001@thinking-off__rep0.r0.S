.globl jacobi1d
.text

jacobi1d:
    # Arguments (System V calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = A (pointer to array)
    # rcx = B (pointer to array)
    
    # Early exit if tsteps <= 0 or n <= 2
    test rdi, rdi
    jle .done
    test rsi, rsi
    jle .done
    cmp rsi, 2
    jle .done
    
    # Save callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov rbp, rdi        # rbp = tsteps
    mov rbx, rsi        # rbx = n
    mov r12, rdx        # r12 = A
    mov r13, rcx        # r13 = B
    
    xor r14, r14        # r14 = step counter
    
.step_loop:
    cmp r14, rbp
    jge .cleanup
    
    # Update B based on A
    # for i = 1 to n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov r15, 1          # r15 = i
    
.update_B_loop:
    cmp r15, rbx
    jge .update_B_done
    cmp r15, rbx
    jge .update_B_done
    lea rax, [r15 - 1]
    cmp rax, rbx
    jge .update_B_done
    
    # Load A[i-1], A[i], A[i+1]
    mov rax, r15
    sub rax, 1
    movsd xmm0, [r12 + rax*8]  # A[i-1]
    
    movsd xmm1, [r12 + r15*8]  # A[i]
    
    mov rax, r15
    add rax, 1
    movsd xmm2, [r12 + rax*8]  # A[i+1]
    
    # Sum them
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    # Divide by 3.0
    movsd xmm3, [.div3]
    divsd xmm0, xmm3
    
    # Store in B[i]
    movsd [r13 + r15*8], xmm0
    
    inc r15
    jmp .update_B_loop
    
.update_B_done:
    # Update A based on B
    # for i = 1 to n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov r15, 1          # r15 = i
    
.update_A_loop:
    cmp r15, rbx
    jge .update_A_done
    lea rax, [r15 - 1]
    cmp rax, rbx
    jge .update_A_done
    
    # Load B[i-1], B[i], B[i+1]
    mov rax, r15
    sub rax, 1
    movsd xmm0, [r13 + rax*8]  # B[i-1]
    
    movsd xmm1, [r13 + r15*8]  # B[i]
    
    mov rax, r15
    add rax, 1
    movsd xmm2, [r13 + rax*8]  # B[i+1]
    
    # Sum them
    addsd xmm0, xmm1
    addsd xmm0, xmm2
    
    # Divide by 3.0
    movsd xmm3, [.div3]
    divsd xmm0, xmm3
    
    # Store in A[i]
    movsd [r12 + r15*8], xmm0
    
    inc r15
    jmp .update_A_loop
    
.update_A_done:
    inc r14
    jmp .step_loop
    
.cleanup:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    
.done:
    ret

.section .data
.div3:
    .double 3.0
