.globl mvt
.text
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # Compute x1 = x1 + A y_1
    # For each i: x1[i] += sum_j(A[i*n + j] * y_1[j])
    
    # Compute x2 = x2 + A^T y_2
    # For each j: x2[j] += sum_i(A[i*n + j] * y_2[i])
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Check if n < 1 (should not happen per spec)
    cmp rdi, 0
    jle .Ldone
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = x1
    mov r14, rdx        # r14 = x2
    mov r15, rcx        # r15 = y_1
    # r8 = y_2 (already set)
    # r9 = A (already set)
    
    # x1 = x1 + A y_1
    xor rbx, rbx        # rbx = i (row index)
.Lloop_i_x1:
    cmp rbx, r12
    jge .Ldone_x1
    
    # Load x1[i]
    mov rax, rbx
    imul rax, 8
    movsd xmm0, [r13 + rax]  # xmm0 = x1[i]
    
    xorpd xmm1, xmm1    # xmm1 = accumulator for sum
    
    xor r10, r10        # r10 = j (column index)
.Lloop_j_x1:
    cmp r10, r12
    jge .Lend_j_x1
    
    # A[i*n + j] at address r9 + (i*n + j)*8
    mov rax, rbx
    imul rax, r12
    add rax, r10
    imul rax, 8
    movsd xmm2, [r9 + rax]   # xmm2 = A[i*n + j]
    
    # y_1[j] at address r15 + j*8
    mov rax, r10
    imul rax, 8
    movsd xmm3, [r15 + rax]  # xmm3 = y_1[j]
    
    mulsd xmm2, xmm3    # xmm2 = A[i*n + j] * y_1[j]
    addsd xmm1, xmm2    # xmm1 += A[i*n + j] * y_1[j]
    
    inc r10
    jmp .Lloop_j_x1
    
.Lend_j_x1:
    # Add accumulated sum to x1[i]
    addsd xmm0, xmm1
    
    # Store result back to x1[i]
    mov rax, rbx
    imul rax, 8
    movsd [r13 + rax], xmm0
    
    inc rbx
    jmp .Lloop_i_x1
    
.Ldone_x1:
    # x2 = x2 + A^T y_2
    # For each j: x2[j] += sum_i(A[i*n + j] * y_2[i])
    
    xor r10, r10        # r10 = j (column index)
.Lloop_j_x2:
    cmp r10, r12
    jge .Ldone
    
    # Load x2[j]
    mov rax, r10
    imul rax, 8
    movsd xmm0, [r14 + rax]  # xmm0 = x2[j]
    
    xorpd xmm1, xmm1    # xmm1 = accumulator for sum
    
    xor rbx, rbx        # rbx = i (row index)
.Lloop_i_x2:
    cmp rbx, r12
    jge .Lend_i_x2
    
    # A[i*n + j] at address r9 + (i*n + j)*8
    mov rax, rbx
    imul rax, r12
    add rax, r10
    imul rax, 8
    movsd xmm2, [r9 + rax]   # xmm2 = A[i*n + j]
    
    # y_2[i] at address r8 + i*8
    mov rax, rbx
    imul rax, 8
    movsd xmm3, [r8 + rax]   # xmm3 = y_2[i]
    
    mulsd xmm2, xmm3    # xmm2 = A[i*n + j] * y_2[i]
    addsd xmm1, xmm2    # xmm1 += A[i*n + j] * y_2[i]
    
    inc rbx
    jmp .Lloop_i_x2
    
.Lend_i_x2:
    # Add accumulated sum to x2[j]
    addsd xmm0, xmm1
    
    # Store result back to x2[j]
    mov rax, r10
    imul rax, 8
    movsd [r14 + rax], xmm0
    
    inc r10
    jmp .Lloop_j_x2
    
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
