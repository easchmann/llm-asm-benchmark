.text
.globl cholesky

cholesky:
    # rdi = n
    # rsi = A
    
    test rdi, rdi
    jle .return_0
    
    xor r8, r8          # j = 0
    
.column_loop:
    cmp r8, rdi
    jge .return_0
    
    # Calculate sum of A[j][k]^2 for k = 0 to j-1
    xorpd xmm1, xmm1    # xmm1 = sum
    
    test r8, r8
    jz .diag_sum_done
    
    xor r10, r10        # k = 0
    
.diag_sum_loop:
    cmp r10, r8
    jge .diag_sum_done
    
    # A[j][k] at index j*n + k
    mov r11, r8
    imul r11, rdi
    add r11, r10
    
    movsd xmm2, [rsi + r11*8]
    mulsd xmm2, xmm2
    addsd xmm1, xmm2
    
    inc r10
    jmp .diag_sum_loop
    
.diag_sum_done:
    # A[j][j] at index j*n + j
    mov r11, r8
    imul r11, rdi
    add r11, r8
    
    # d = A[j][j] - sum
    movsd xmm0, [rsi + r11*8]
    subsd xmm0, xmm1
    
    # Check if d > 0
    xorpd xmm2, xmm2
    comisd xmm0, xmm2
    jbe .return_j_plus_1
    
    # A[j][j] = sqrt(d)
    sqrtsd xmm0, xmm0
    movsd [rsi + r11*8], xmm0
    
    # Process rows i from j+1 to n-1
    lea r9, [r8 + 1]
    cmp r9, rdi
    jge .next_column
    
.row_loop:
    # A[i][j] at index i*n + j
    mov r12, r9
    imul r12, rdi
    add r12, r8
    
    # Calculate sum of A[i][k]*A[j][k] for k = 0 to j-1
    xorpd xmm1, xmm1
    
    test r8, r8
    jz .prod_sum_done
    
    xor r10, r10        # k = 0
    
.prod_sum_loop:
    cmp r10, r8
    jge .prod_sum_done
    
    # A[i][k] at index i*n + k
    mov r11, r9
    imul r11, rdi
    add r11, r10
    movsd xmm2, [rsi + r11*8]
    
    # A[j][k] at index j*n + k
    mov r11, r8
    imul r11, rdi
    add r11, r10
    movsd xmm3, [rsi + r11*8]
    
    mulsd xmm2, xmm3
    addsd xmm1, xmm2
    
    inc r10
    jmp .prod_sum_loop
    
.prod_sum_done:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    movsd xmm0, [rsi + r12*8]
    subsd xmm0, xmm1
    
    # Get A[j][j]
    mov r11, r8
    imul r11, rdi
    add r11, r8
    
    movsd xmm2, [rsi + r11*8]
    divsd xmm0, xmm2
    
    movsd [rsi + r12*8], xmm0
    
    inc r9
    cmp r9, rdi
    jl .row_loop
    
.next_column:
    inc r8
    jmp .column_loop
    
.return_j_plus_1:
    mov rax, r8
    add rax, 1
    ret
    
.return_0:
    xor rax, rax
    ret
