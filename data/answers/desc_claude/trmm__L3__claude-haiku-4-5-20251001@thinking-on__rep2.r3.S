.data
.align 8
one: .double 1.0

.text
.globl trmm

trmm:
    pushq %rbp
    movq %rsp, %rbp
    
    # Outer loop over rows i of B
    xorq %r9, %r9              # r9 = i = 0
.L_row_loop:
    cmpq %rdi, %r9             # if i >= m, done
    jge .L_done
    
    # Middle loop over columns j of B
    xorq %r8, %r8              # r8 = j = 0
.L_col_loop:
    cmpq %rsi, %r8             # if j >= n, next row
    jge .L_next_row
    
    # Inner loop: accumulate sum of A[k,i] * B[k,j] for k in [i, m)
    pxor %xmm1, %xmm1          # xmm1 = 0.0 (accumulator)
    movq %r9, %r10             # r10 = k = i
.L_sum_loop:
    cmpq %rdi, %r10            # if k >= m, done with sum
    jge .L_store_result
    
    # Determine A[k,i]: diagonal is 1.0, below diagonal read from memory
    cmpq %r9, %r10             # if k == i (diagonal)
    je .L_diagonal
    
    # k > i, load A[k,i] from memory
    movq %r10, %rax            # rax = k
    imulq %rdi, %rax           # rax = k*m
    addq %r9, %rax             # rax = k*m + i
    movsd (%rdx,%rax,8), %xmm2 # xmm2 = A[k,i]
    jmp .L_load_B
    
.L_diagonal:
    # A[i,i] = 1.0 (unit diagonal)
    movsd one(%rip), %xmm2     # xmm2 = 1.0
    
.L_load_B:
    # Load B[k,j]
    movq %r10, %r11            # r11 = k
    imulq %rsi, %r11           # r11 = k*n
    addq %r8, %r11             # r11 = k*n + j
    movsd (%rcx,%r11,8), %xmm3 # xmm3 = B[k,j]
    
    # Accumulate: sum += A[k,i] * B[k,j]
    mulsd %xmm3, %xmm2         # xmm2 = A[k,i] * B[k,j]
    addsd %xmm2, %xmm1         # xmm1 += xmm2
    
    incq %r10                   # k++
    jmp .L_sum_loop
    
.L_store_result:
    # Scale by alpha and store: B[i,j] = alpha * sum
    mulsd %xmm0, %xmm1         # xmm1 = alpha * sum
    
    # Compute B[i,j] address: &B + (i*n + j)*8
    movq %r9, %rax             # rax = i
    imulq %rsi, %rax           # rax = i*n
    addq %r8, %rax             # rax = i*n + j
    movsd %xmm1, (%rcx,%rax,8) # B[i,j] = alpha * sum
    
    incq %r8                    # j++
    jmp .L_col_loop
    
.L_next_row:
    incq %r9                    # i++
    jmp .L_row_loop
    
.L_done:
    popq %rbp
    ret
