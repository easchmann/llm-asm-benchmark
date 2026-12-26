.globl cholesky

cholesky:
    # Arguments:
    # rdi = n
    # rsi = A (pointer to matrix)
    
    # Return value: 0 on success, j+1 if not positive definite at column j
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # rdi = n
    # rsi = A
    # r12 = n (saved)
    # r13 = current column j
    # r14 = n (for calculations)
    
    mov r12, rdi        # r12 = n
    mov r14, rdi        # r14 = n
    xor r13, r13        # j = 0
    
    # Check if n < 1
    cmp r12, 1
    jl .success
    
.column_loop:
    cmp r13, r12
    jge .success
    
    # Calculate index for A[j][j]
    mov rax, r13
    imul rax, r14       # rax = j * n
    add rax, r13        # rax = j * n + j
    lea r15, [rsi + rax*8]  # r15 points to A[j][j]
    
    # Calculate d = A[j][j] - sum of A[j][k]^2 for k < j
    movsd xmm0, [r15]   # xmm0 = A[j][j]
    
    # Sum loop for k from 0 to j-1
    xor rbx, rbx        # k = 0
    xorpd xmm1, xmm1   # xmm1 = sum = 0.0
    
.sum_k_loop:
    cmp rbx, r13
    jge .sum_k_end
    
    # Calculate A[j][k]
    mov rax, r13
    imul rax, r14       # rax = j * n
    add rax, rbx        # rax = j * n + k
    movsd xmm2, [rsi + rax*8]  # xmm2 = A[j][k]
    
    mulsd xmm2, xmm2    # xmm2 = A[j][k]^2
    addsd xmm1, xmm2    # sum += A[j][k]^2
    
    inc rbx
    jmp .sum_k_loop
    
.sum_k_end:
    subsd xmm0, xmm1    # d = A[j][j] - sum
    
    # Check if d > 0
    xorpd xmm2, xmm2
    comisd xmm0, xmm2
    jbe .not_positive
    
    # A[j][j] = sqrt(d)
    sqrtsd xmm0, xmm0
    movsd [r15], xmm0   # Store sqrt(d) in A[j][j]
    
    # Now process rows i from j+1 to n-1
    lea rbx, [r13 + 1]  # i = j + 1
    
.row_loop:
    cmp rbx, r12
    jge .next_column
    
    # Calculate A[i][j]
    mov rax, rbx
    imul rax, r14       # rax = i * n
    add rax, r13        # rax = i * n + j
    lea r15, [rsi + rax*8]  # r15 points to A[i][j]
    
    movsd xmm0, [r15]   # xmm0 = A[i][j]
    
    # Sum loop for k from 0 to j-1
    xor rcx, rcx        # k = 0
    xorpd xmm1, xmm1   # xmm1 = sum = 0.0
    
.sum_ik_loop:
    cmp rcx, r13
    jge .sum_ik_end
    
    # Calculate A[i][k]
    mov rax, rbx
    imul rax, r14       # rax = i * n
    add rax, rcx        # rax = i * n + k
    movsd xmm2, [rsi + rax*8]  # xmm2 = A[i][k]
    
    # Calculate A[j][k]
    mov rax, r13
    imul rax, r14       # rax = j * n
    add rax, rcx        # rax = j * n + k
    movsd xmm3, [rsi + rax*8]  # xmm3 = A[j][k]
    
    mulsd xmm2, xmm3    # xmm2 = A[i][k] * A[j][k]
    addsd xmm1, xmm2    # sum += A[i][k] * A[j][k]
    
    inc rcx
    jmp .sum_ik_loop
    
.sum_ik_end:
    subsd xmm0, xmm1    # xmm0 = A[i][j] - sum
    
    # Divide by A[j][j]
    mov rax, r13
    imul rax, r14
    add rax, r13
    movsd xmm2, [rsi + rax*8]  # xmm2 = A[j][j]
    
    divsd xmm0, xmm2    # xmm0 = (A[i][j] - sum) / A[j][j]
    movsd [r15], xmm0   # Store result in A[i][j]
    
    inc rbx
    jmp .row_loop
    
.next_column:
    inc r13
    jmp .column_loop
    
.success:
    xor eax, eax        # return 0
    jmp .done
    
.not_positive:
    mov eax, r13d       # eax = j
    inc eax              # eax = j + 1
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
