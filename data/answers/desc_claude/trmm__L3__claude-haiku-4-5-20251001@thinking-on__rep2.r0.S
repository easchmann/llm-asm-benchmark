.text
.globl trmm

trmm:
    # Arguments (System V AMD64 ABI):
    # rdi = m (matrix dimension)
    # rsi = n (number of columns in B)
    # xmm0 = alpha (scalar)
    # rdx = A (pointer to m x m unit lower triangular matrix, row-major)
    # rcx = B (pointer to m x n matrix, row-major)
    #
    # Computation: B := alpha * A^T * B
    # Since A is unit lower triangular with diagonal 1,
    # we compute: B[i,j] = alpha * sum_{k=i}^{m-1} A[k,i] * B[k,j]

    push rbp
    mov rbp, rsp
    
    # Outer loop over rows i of B
    xor r9, r9              # r9 = i = 0
.L_row_loop:
    cmp r9, rdi             # if i >= m, done
    jge .L_done
    
    # Middle loop over columns j of B
    xor r8, r8              # r8 = j = 0
.L_col_loop:
    cmp r8, rsi             # if j >= n, next row
    jge .L_next_row
    
    # Inner loop: accumulate sum of A[k,i] * B[k,j] for k in [i, m)
    pxor %xmm1, %xmm1      # xmm1 = 0.0 (accumulator)
    mov r9, r10             # r10 = k = i
.L_sum_loop:
    cmp r10, rdi            # if k >= m, done with sum
    jge .L_store_result
    
    # Compute A[k,i] address: &A + (k*m + i)*8
    mov r10, rax            # rax = k
    imul rdi, rax           # rax = k*m (multiply by m)
    add r9, rax             # rax = k*m + i (element index)
    movsd (%rdx,%rax,8), %xmm2  # xmm2 = A[k,i]
    
    # Compute B[k,j] address: &B + (k*n + j)*8
    mov r10, r11            # r11 = k
    imul rsi, r11           # r11 = k*n (multiply by n)
    add r8, r11             # r11 = k*n + j (element index)
    movsd (%rcx,%r11,8), %xmm3  # xmm3 = B[k,j]
    
    # Accumulate: sum += A[k,i] * B[k,j]
    mulsd %xmm3, %xmm2      # xmm2 = A[k,i] * B[k,j]
    addsd %xmm2, %xmm1      # xmm1 += xmm2
    
    inc r10                 # k++
    jmp .L_sum_loop
    
.L_store_result:
    # Scale by alpha and store: B[i,j] = alpha * sum
    mulsd %xmm0, %xmm1      # xmm1 = alpha * sum
    
    # Compute B[i,j] address: &B + (i*n + j)*8
    mov r9, rax             # rax = i
    imul rsi, rax           # rax = i*n (multiply by n)
    add r8, rax             # rax = i*n + j (element index)
    movsd %xmm1, (%rcx,%rax,8)  # B[i,j] = alpha * sum
    
    inc r8                  # j++
    jmp .L_col_loop
    
.L_next_row:
    inc r9                  # i++
    jmp .L_row_loop
    
.L_done:
    pop rbp
    ret
