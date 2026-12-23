.globl trmm
.text
trmm:
    // Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    // Note: A is at rdx (3rd integer argument)
    //       B is at rcx (4th integer argument)
    
    test rdi, rdi
    jz .done
    test rsi, rsi
    jz .done
    
    // Prepare alpha for 2-lane vector operations (replicate to both lanes)
    movddup xmm5, xmm0
    
    xor r8, r8          // i = 0
    
.row_loop:
    cmp r8, rdi
    jge .done
    
    // Compute offset to B[i, 0] in terms of doubles (i*n)
    mov r10, r8
    imul r10, rsi
    
    xor r9, r9          // j = 0
    
.col_loop:
    // Check if we can process 2 columns (j+2 <= n)
    lea rax, [r9 + 2]
    cmp rax, rsi
    jg .process_single_col
    
    // Process columns j and j+1 together using SSE2
    mov rax, r10
    add rax, r9
    
    // Load B[i, j] and B[i, j+1]
    movupd xmm1, [rcx + rax*8]
    
    xorpd xmm2, xmm2            // accumulator = 0
    
    mov r11, r8
    add r11, 1                  // k = i + 1
    
.sum_loop_2:
    cmp r11, rdi
    jge .sum_done_2
    
    // Load A[k, i] at offset k*m + i
    mov rax, r11
    imul rax, rdi
    add rax, r8
    movsd xmm3, [rdx + rax*8]
    
    // Replicate A[k, i] to both lanes
    movddup xmm3, xmm3
    
    // Load B[k, j] and B[k, j+1] at offset k*n + j
    mov rax, r11
    imul rax, rsi
    add rax, r9
    movupd xmm4, [rcx + rax*8]
    
    // Multiply and accumulate
    mulpd xmm3, xmm4
    addpd xmm2, xmm3
    
    inc r11
    jmp .sum_loop_2
    
.sum_done_2:
    // B[i, j:j+2] = alpha * (B[i, j:j+2] + sum)
    addpd xmm1, xmm2
    mulpd xmm1, xmm5
    
    mov rax, r10
    add rax, r9
    movupd [rcx + rax*8], xmm1
    
    add r9, 2
    jmp .col_loop
    
.process_single_col:
    cmp r9, rsi
    jge .next_row
    
    // Process a single column at index j
    mov rax, r10
    add rax, r9
    
    movsd xmm1, [rcx + rax*8]    // Load B[i, j]
    
    xorpd xmm2, xmm2            // accumulator = 0
    
    mov r11, r8
    add r11, 1
    
.sum_loop_1:
    cmp r11, rdi
    jge .sum_done_1
    
    // Load A[k, i]
    mov rax, r11
    imul rax, rdi
    add rax, r8
    movsd xmm3, [rdx + rax*8]
    
    // Load B[k, j]
    mov rax, r11
    imul rax, rsi
    add rax, r9
    movsd xmm4, [rcx + rax*8]
    
    // Multiply and accumulate
    mulsd xmm3, xmm4
    addsd xmm2, xmm3
    
    inc r11
    jmp .sum_loop_1
    
.sum_done_1:
    // B[i, j] = alpha * (B[i, j] + sum)
    addsd xmm1, xmm2
    mulsd xmm1, xmm0
    
    mov rax, r10
    add rax, r9
    movsd [rcx + rax*8], xmm1
    
    inc r9
    jmp .col_loop
    
.next_row:
    inc r8
    jmp .row_loop
    
.done:
    ret
