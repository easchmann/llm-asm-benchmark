.globl mvt
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    test rdi, rdi
    jz .done
    
    # Part 1: x1 += A * y_1
    xor r10, r10        # i = 0
.loop1_i:
    cmp r10, rdi
    jge .loop2_start
    
    # rax = address of A[i*n]
    mov rax, r10
    imul rax, rdi
    imul rax, 8
    add rax, r9
    
    # xmm0 = x1[i]
    movsd xmm0, [rsi + r10*8]
    
    # xmm1 = dot product accumulator
    xor r11, r11        # j = 0
    xorpd xmm1, xmm1
.loop1_j:
    cmp r11, rdi
    jge .loop1_j_done
    
    # Load A[i*n + j] and y_1[j], compute product and add to accumulator
    movsd xmm2, [rax + r11*8]
    movsd xmm3, [rcx + r11*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r11
    jmp .loop1_j
.loop1_j_done:
    # x1[i] += accumulator
    addsd xmm0, xmm1
    movsd [rsi + r10*8], xmm0
    
    inc r10
    jmp .loop1_i
    
.loop2_start:
    # Part 2: x2 += A^T * y_2
    xor r10, r10        # i = 0
.loop2_i:
    cmp r10, rdi
    jge .done
    
    # xmm0 = x2[i]
    movsd xmm0, [rdx + r10*8]
    
    # xmm1 = dot product accumulator
    xor r11, r11        # j = 0
    xorpd xmm1, xmm1
.loop2_j:
    cmp r11, rdi
    jge .loop2_j_done
    
    # Calculate address of A[j*n + i]
    mov rax, r11
    imul rax, rdi
    add rax, r10
    imul rax, 8
    add rax, r9
    
    # Load A[j*n + i] and y_2[j], compute product and add to accumulator
    movsd xmm2, [rax]
    movsd xmm3, [r8 + r11*8]
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r11
    jmp .loop2_j
.loop2_j_done:
    # x2[i] += accumulator
    addsd xmm0, xmm1
    movsd [rdx + r10*8], xmm0
    
    inc r10
    jmp .loop2_i
    
.done:
    ret
