.globl mvt

mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    push r12
    push r13
    
    mov r12, rdi         # r12 = n
    xor r10d, r10d       # r10 = i (outer loop counter)
    
    # Part 1: x1 = x1 + A * y_1
    # For each row i: x1[i] += sum_j A[i*n+j] * y_1[j]
.loop1_i:
    cmp r10d, r12d
    jge .part2
    
    xorpd xmm0, xmm0     # accumulator for dot product
    xor r11d, r11d       # r11 = j (inner loop counter)
    
    # Calculate address of A[i*n]
    mov rax, r10
    imul rax, r12
    lea r13, [r9 + rax*8]
    
.loop1_j:
    cmp r11d, r12d
    jge .loop1_j_done
    
    # Load A[i*n+j] and y_1[j], multiply and accumulate
    movsd xmm1, [r13 + r11*8]
    mulsd xmm1, [rcx + r11*8]
    addsd xmm0, xmm1
    
    inc r11d
    jmp .loop1_j
    
.loop1_j_done:
    # x1[i] += accumulator
    addsd xmm0, [rsi + r10*8]
    movsd [rsi + r10*8], xmm0
    
    inc r10d
    jmp .loop1_i
    
    # Part 2: x2 = x2 + A^T * y_2
    # For each row i of A, update columns of x2:
    # x2[j] += A[i*n+j] * y_2[i]
.part2:
    xor r10d, r10d       # r10 = i
    
.loop2_i:
    cmp r10d, r12d
    jge .done
    
    movsd xmm0, [r8 + r10*8]  # xmm0 = y_2[i]
    
    # Calculate address of A[i*n]
    mov rax, r10
    imul rax, r12
    lea r13, [r9 + rax*8]
    
    xor r11d, r11d       # r11 = j
    
.loop2_j:
    cmp r11d, r12d
    jge .loop2_j_done
    
    # x2[j] += A[i*n+j] * y_2[i]
    movsd xmm1, [r13 + r11*8]
    mulsd xmm1, xmm0
    addsd xmm1, [rdx + r11*8]
    movsd [rdx + r11*8], xmm1
    
    inc r11d
    jmp .loop2_j
    
.loop2_j_done:
    inc r10d
    jmp .loop2_i
    
.done:
    pop r13
    pop r12
    ret
