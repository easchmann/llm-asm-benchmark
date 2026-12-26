.global trmv

.text
trmv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)
    
    # We need to compute y = L * x where L is lower triangular
    # y[i] = sum(L[i,j] * x[j]) for j = 0 to i
    
    # Check if n < 1 (shouldn't happen, but be safe)
    cmp $1, %rdi
    jl .trmv_done
    
    xor %rax, %rax          # i = 0 (row index)
    
.trmv_row_loop:
    cmp %rax, %rdi          # while i < n
    jle .trmv_done
    
    # Compute y[i] = sum of L[i,j] * x[j] for j = 0 to i
    xorpd %xmm0, %xmm0     # y[i] = 0.0 (accumulator)
    xor %r8, %r8            # j = 0 (column index)
    
.trmv_col_loop:
    cmp %r8, %rax           # while j <= i
    jl .trmv_col_loop_end
    
    # Load L[i,j] from L[i*n + j]
    mov %rax, %r9           # r9 = i
    imul %rdi, %r9          # r9 = i * n
    add %r8, %r9            # r9 = i * n + j
    movsd (%rsi,%r9,8), %xmm1  # xmm1 = L[i,j]
    
    # Load x[j]
    movsd (%rdx,%r8,8), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1      # xmm1 = L[i,j] * x[j]
    addsd %xmm1, %xmm0      # y[i] += L[i,j] * x[j]
    
    inc %r8                  # j++
    jmp .trmv_col_loop
    
.trmv_col_loop_end:
    # Store y[i]
    movsd %xmm0, (%rcx,%rax,8)  # y[i] = accumulator
    
    inc %rax                 # i++
    jmp .trmv_row_loop
    
.trmv_done:
    ret
