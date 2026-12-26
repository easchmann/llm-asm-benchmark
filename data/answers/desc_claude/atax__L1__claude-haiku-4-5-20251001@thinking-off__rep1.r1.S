.globl atax

atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8 = y
    # r9 = tmp
    
    # Handle edge case: if n <= 0, return
    cmp $0, %rsi
    jle .Lreturn
    
    # Handle edge case: if m <= 0, return
    cmp $0, %rdi
    jle .Lreturn
    
    # Initialize y to zeros
    # We need to zero n elements of y (double precision = 8 bytes each)
    xorpd %xmm0, %xmm0        # xmm0 = 0.0
    xor %rax, %rax            # rax = 0 (counter)
    
.Lzero_y_loop:
    cmp %rsi, %rax
    jge .Lzero_y_done
    
    movsd %xmm0, (%r8, %rax, 8)  # y[rax] = 0.0
    inc %rax
    jmp .Lzero_y_loop
    
.Lzero_y_done:
    # Main loop: for each row i of A
    xor %r10, %r10            # r10 = i (row counter)
    
.Lrow_loop:
    cmp %rdi, %r10
    jge .Lrow_loop_end
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    xorpd %xmm1, %xmm1       # xmm1 = accumulator (tmp[i])
    xor %r11, %r11            # r11 = j (column counter)
    
    # Calculate base address: A[i*n + 0]
    mov %r10, %rax
    imul %rsi, %rax           # rax = i*n
    
.Linner_sum_loop:
    cmp %rsi, %r11
    jge .Linner_sum_done
    
    # Load A[i*n + j] and x[j], multiply and accumulate
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm3    # xmm3 = x[j]
    mulsd %xmm3, %xmm2              # xmm2 = A[i*n + j] * x[j]
    addsd %xmm2, %xmm1              # xmm1 += xmm2
    
    inc %rax
    inc %r11
    jmp .Linner_sum_loop
    
.Linner_sum_done:
    # Store tmp[i]
    movsd %xmm1, (%r9, %r10, 8)
    
    # Inner loop: for each column j, y[j] += A[i][j] * tmp[i]
    xor %r11, %r11            # r11 = j (column counter)
    
    # Calculate base address again: A[i*n + 0]
    mov %r10, %rax
    imul %rsi, %rax           # rax = i*n
    
.Linner_y_loop:
    cmp %rsi, %r11
    jge .Linner_y_done
    
    # Load A[i*n + j], multiply by tmp[i], and add to y[j]
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%r9, %r10, 8), %xmm3     # xmm3 = tmp[i]
    mulsd %xmm3, %xmm2              # xmm2 = A[i*n + j] * tmp[i]
    
    movsd (%r8, %r11, 8), %xmm4     # xmm4 = y[j]
    addsd %xmm2, %xmm4              # xmm4 += xmm2
    movsd %xmm4, (%r8, %r11, 8)     # y[j] = xmm4
    
    inc %rax
    inc %r11
    jmp .Linner_y_loop
    
.Linner_y_done:
    inc %r10
    jmp .Lrow_loop
    
.Lrow_loop_end:
.Lreturn:
    ret
