.globl trmv
.p2align 4
trmv:
    # Arguments:
    # rdi = n (number of rows/columns)
    # rsi = L (pointer to lower triangular matrix)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    
    # Check if n < 1
    cmp $1, %rdi
    jl .done
    
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    xor %r8, %r8            # i = 0 (row index)
    
.row_loop:
    cmp %r8, %rdi           # if (i >= n) break
    jle .done
    
    xorpd %xmm0, %xmm0      # sum = 0.0
    
    xor %r9, %r9            # j = 0 (column index)
    
.col_loop:
    cmp %r9, %r8            # if (j > i) break inner loop
    jl .col_loop_end
    
    # Calculate index in L: i*n + j
    mov %r8, %r10
    imul %rdi, %r10         # r10 = i * n
    add %r9, %r10           # r10 = i * n + j
    
    # Load L[i*n + j]
    movsd (%rsi,%r10,8), %xmm1
    
    # Load x[j]
    movsd (%rdx,%r9,8), %xmm2
    
    # Multiply L[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    
    # Add to sum
    addsd %xmm1, %xmm0
    
    inc %r9                 # j++
    jmp .col_loop
    
.col_loop_end:
    # Store sum in y[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8                 # i++
    jmp .row_loop
    
.done:
    ret
