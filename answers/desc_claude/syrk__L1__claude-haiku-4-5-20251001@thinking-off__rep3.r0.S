.globl syrk

.text
syrk:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = m
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = C (pointer)
    # rcx = A (pointer)
    
    # We need to compute: C[i][j] = beta * C[i][j] + alpha * sum_k(A[i][k] * A[j][k])
    # for each i from 0 to n-1, and j from 0 to i
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Save arguments in callee-saved registers for easier access
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = m
    movsd [rsp], xmm0   # [rsp] = alpha
    movsd [rsp+8], xmm1 # [rsp+8] = beta
    mov r14, rdx        # r14 = C
    mov r15, rcx        # r15 = A
    
    # Check if n <= 0
    cmp r12, 0
    jle .done
    
    xor r8, r8          # r8 = i (loop counter for rows)
    
.loop_i:
    cmp r8, r12
    jge .done
    
    xor r9, r9          # r9 = j (loop counter for columns, j <= i)
    
.loop_j:
    cmp r9, r8
    jg .next_i
    
    # Compute dot product: sum over k of A[i][k] * A[j][k]
    # A[i][k] is at A + i*m*8 + k*8
    # A[j][k] is at A + j*m*8 + k*8
    
    xorpd xmm2, xmm2    # xmm2 accumulates the sum (use 1 double for simplicity)
    
    # Check if m > 0
    cmp r13, 0
    jle .sum_done
    
    xor r10, r10        # r10 = k (loop counter for inner product)
    
.loop_k:
    cmp r10, r13
    jge .sum_done
    
    # Load A[i][k]
    mov rax, r8
    imul rax, r13       # rax = i * m
    add rax, r10        # rax = i*m + k
    movsd xmm3, [r15 + rax*8]  # xmm3 = A[i][k]
    
    # Load A[j][k]
    mov rax, r9
    imul rax, r13       # rax = j * m
    add rax, r10        # rax = j*m + k
    movsd xmm4, [r15 + rax*8]  # xmm4 = A[j][k]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4    # xmm3 = A[i][k] * A[j][k]
    addsd xmm2, xmm3    # xmm2 += A[i][k] * A[j][k]
    
    inc r10
    jmp .loop_k
    
.sum_done:
    # Now xmm2 contains the dot product
    # Compute: C[i][j] = beta * C[i][j] + alpha * sum
    
    # Load C[i][j]
    mov rax, r8
    imul rax, r12       # rax = i * n
    add rax, r9         # rax = i*n + j
    movsd xmm3, [r14 + rax*8]  # xmm3 = C[i][j]
    
    # Load alpha and beta
    movsd xmm0, [rsp]   # xmm0 = alpha
    movsd xmm1, [rsp+8] # xmm1 = beta
    
    # Compute: beta * C[i][j] + alpha * sum
    mulsd xmm1, xmm3    # xmm1 = beta * C[i][j]
    mulsd xmm0, xmm2    # xmm0 = alpha * sum
    addsd xmm1, xmm0    # xmm1 = beta*C[i][j] + alpha*sum
    
    # Store result back to C[i][j]
    movsd [r14 + rax*8], xmm1
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
