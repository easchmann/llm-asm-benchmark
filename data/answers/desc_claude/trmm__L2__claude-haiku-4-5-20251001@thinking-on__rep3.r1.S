.globl trmm
.text
trmm:
    // Arguments: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    
    testq %rdi, %rdi
    jz .done
    testq %rsi, %rsi
    jz .done
    
    // Prepare alpha for 2-lane vector operations (replicate to both lanes)
    movsd %xmm0, %xmm5
    unpcklpd %xmm5, %xmm5
    
    xorq %r8, %r8          // i = 0
    
.row_loop:
    cmpq %rdi, %r8
    jge .done
    
    // Compute offset to B[i, 0] in terms of doubles (i*n)
    movq %r8, %r10
    imulq %rsi, %r10
    
    xorq %r9, %r9          // j = 0
    
.col_loop:
    // Check if we can process 2 columns (j+2 <= n)
    leaq 2(%r9), %rax
    cmpq %rsi, %rax
    jg .process_single_col
    
    // Process columns j and j+1 together using SSE2
    movq %r10, %rax
    addq %r9, %rax
    
    // Load B[i, j] and B[i, j+1]
    movupd (%rcx, %rax, 8), %xmm1
    
    xorpd %xmm2, %xmm2            // accumulator = 0
    
    movq %r8, %r11
    addq $1, %r11                  // k = i + 1
    
.sum_loop_2:
    cmpq %rdi, %r11
    jge .sum_done_2
    
    // Load A[k, i] at offset k*m + i
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rdx, %rax, 8), %xmm3
    
    // Replicate A[k, i] to both lanes
    unpcklpd %xmm3, %xmm3
    
    // Load B[k, j] and B[k, j+1] at offset k*n + j
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    movupd (%rcx, %rax, 8), %xmm4
    
    // Multiply and accumulate
    mulpd %xmm4, %xmm3
    addpd %xmm3, %xmm2
    
    incq %r11
    jmp .sum_loop_2
    
.sum_done_2:
    // B[i, j:j+2] = alpha * (B[i, j:j+2] + sum)
    addpd %xmm2, %xmm1
    mulpd %xmm5, %xmm1
    
    movq %r10, %rax
    addq %r9, %rax
    movupd %xmm1, (%rcx, %rax, 8)
    
    addq $2, %r9
    jmp .col_loop
    
.process_single_col:
    cmpq %rsi, %r9
    jge .next_row
    
    // Process a single column at index j
    movq %r10, %rax
    addq %r9, %rax
    
    movsd (%rcx, %rax, 8), %xmm1    // Load B[i, j]
    
    xorpd %xmm2, %xmm2            // accumulator = 0
    
    movq %r8, %r11
    addq $1, %r11
    
.sum_loop_1:
    cmpq %rdi, %r11
    jge .sum_done_1
    
    // Load A[k, i]
    movq %r11, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rdx, %rax, 8), %xmm3
    
    // Load B[k, j]
    movq %r11, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    movsd (%rcx, %rax, 8), %xmm4
    
    // Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    incq %r11
    jmp .sum_loop_1
    
.sum_done_1:
    // B[i, j] = alpha * (B[i, j] + sum)
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    
    movq %r10, %rax
    addq %r9, %rax
    movsd %xmm1, (%rcx, %rax, 8)
    
    incq %r9
    jmp .col_loop
    
.next_row:
    incq %r8
    jmp .row_loop
    
.done:
    ret
