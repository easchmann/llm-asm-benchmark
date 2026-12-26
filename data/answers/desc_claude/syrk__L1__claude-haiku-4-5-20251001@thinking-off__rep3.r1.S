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
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, $32
    
    # Save arguments in callee-saved registers
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = m
    movsd xmm0, xmm0    # ensure alpha is in xmm0
    movsd xmm1, xmm1    # ensure beta is in xmm1
    movsd [rsp], xmm0   # [rsp] = alpha
    movsd [rsp + 8], xmm1 # [rsp+8] = beta
    mov r14, rdx        # r14 = C
    mov r15, rcx        # r15 = A
    
    # Check if n <= 0
    cmp r12, $0
    jle .done
    
    xor r8, r8          # r8 = i (row counter)
    
.loop_i:
    cmp r8, r12
    jge .done
    
    xor r9, r9          # r9 = j (column counter, j <= i)
    
.loop_j:
    cmp r9, r8
    jg .next_i
    
    # Compute dot product: sum over k of A[i][k] * A[j][k]
    xorpd xmm2, xmm2    # xmm2 accumulates the sum
    
    # Check if m > 0
    cmp r13, $0
    jle .sum_done
    
    xor r10, r10        # r10 = k (inner loop counter)
    
.loop_k:
    cmp r10, r13
    jge .sum_done
    
    # Load A[i][k]
    mov rax, r8
    imul rax, r13       # rax = i * m
    add rax, r10        # rax = i*m + k
    movsd xmm3, [r15 + rax*8]  # xmm3 = A[i][k]
    
    # Load A[j][k]
    mov rbx, r9
    imul rbx, r13       # rbx = j * m
    add rbx, r10        # rbx = j*m + k
    movsd xmm4, [r15 + rbx*8]  # xmm4 = A[j][k]
    
    # Multiply and accumulate
    mulsd xmm3, xmm4    # xmm3 = A[i][k] * A[j][k]
    addsd xmm2, xmm3    # xmm2 += A[i][k] * A[j][k]
    
    inc r10
    jmp .loop_k
    
.sum_done:
    # xmm2 now contains the dot product
    # Compute: C[i][j] = beta * C[i][j] + alpha * sum
    
    # Load C[i][j]
    mov rax, r8
    imul rax, r12       # rax = i * n
    add rax, r9         # rax = i*n + j
    movsd xmm3, [r14 + rax*8]  # xmm3 = C[i][j]
    
    # Load alpha and beta from stack
    movsd xmm5, [rsp]   # xmm5 = alpha
    movsd xmm6, [rsp + 8] # xmm6 = beta
    
    # Compute: beta * C[i][j] + alpha * sum
    mulsd xmm6, xmm3    # xmm6 = beta * C[i][j]
    mulsd xmm5, xmm2    # xmm5 = alpha * sum
    addsd xmm6, xmm5    # xmm6 = beta*C[i][j] + alpha*sum
    
    # Store result back to C[i][j]
    movsd [r14 + rax*8], xmm6
    
    inc r9
    jmp .loop_j
    
.next_i:
    inc r8
    jmp .loop_i
    
.done:
    add rsp, $32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
