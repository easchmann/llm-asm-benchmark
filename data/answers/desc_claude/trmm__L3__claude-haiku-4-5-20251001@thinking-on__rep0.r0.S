.globl trmm
trmm:
    # Arguments:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B
    #
    # Algorithm:
    # B[i,j] = alpha * (B[i,j] + sum(A[k,i] * B[k,j] for k = i+1 to m-1))
    # Since A is unit lower triangular, A^T is unit upper triangular.
    # This computes B = alpha * A^T * B

    xor r8, r8              # i = 0
.L_i_loop:
    cmp r8, rdi             # while i < m
    jge .L_done
    
    xor r9, r9              # j = 0
.L_j_loop:
    cmp r9, rsi             # while j < n
    jge .L_next_i
    
    # Load B[i,j]
    mov r10, r8
    imul r10, rsi           # r10 = i * n
    add r10, r9             # r10 = i * n + j
    movsd xmm1, [rcx + r10*8]
    
    # Compute sum of A[k,i] * B[k,j] for k > i
    xorpd xmm2, xmm2       # sum = 0
    mov r10, r8
    inc r10                 # k = i + 1
    
.L_k_loop:
    cmp r10, rdi            # while k < m
    jge .L_k_done
    
    # Load A[k,i]
    mov r11, r10
    imul r11, rdi           # r11 = k * m
    add r11, r8             # r11 = k * m + i
    movsd xmm3, [rdx + r11*8]
    
    # Load B[k,j]
    mov r11, r10
    imul r11, rsi           # r11 = k * n
    add r11, r9             # r11 = k * n + j
    movsd xmm4, [rcx + r11*8]
    
    # Accumulate: sum += A[k,i] * B[k,j]
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r10
    jmp .L_k_loop
    
.L_k_done:
    # B[i,j] = alpha * (B[i,j] + sum)
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    
    # Store B[i,j]
    mov r10, r8
    imul r10, rsi           # r10 = i * n
    add r10, r9             # r10 = i * n + j
    movsd [rcx + r10*8], xmm1
    
    inc r9
    jmp .L_j_loop
    
.L_next_i:
    inc r8
    jmp .L_i_loop
    
.L_done:
    ret
