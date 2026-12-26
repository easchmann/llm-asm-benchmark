.globl atax
.type atax, @function
atax:
    # Arguments:
    # %rdi = m (number of rows)
    # %rsi = n (number of columns)
    # %rdx = A (pointer to matrix)
    # %rcx = x (pointer to input vector)
    # %r8 = y (pointer to output vector)
    # %r9 = tmp (pointer to temporary vector)
    
    # Check if n <= 0
    test %rsi, %rsi
    jle skip_init_y
    
    # Initialize y with zeros
    # for (long j = 0; j < n; j++) y[j] = 0.0;
    xor %rax, %rax          # j = 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    
init_y_loop:
    cmp %rsi, %rax          # j < n?
    jge skip_init_y
    movsd %xmm0, (%r8, %rax, 8)     # y[j] = 0.0
    inc %rax
    jmp init_y_loop
    
skip_init_y:
    # Check if m <= 0
    test %rdi, %rdi
    jle done
    
    # Main outer loop
    # for (long i = 0; i < m; i++)
    xor %r10, %r10          # i = 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    
outer_loop:
    cmp %rdi, %r10          # i < m?
    jge done
    
    # tmp[i] = 0.0
    movsd %xmm0, (%r9, %r10, 8)
    
    # Inner loop 1: accumulate tmp[i] += A[i*n + j] * x[j]
    xor %r11, %r11          # j = 0
    
inner_loop1:
    cmp %rsi, %r11          # j < n?
    jge inner_loop1_done
    
    # Calculate index: A[i*n + j]
    mov %r10, %rax          # rax = i
    imul %rsi, %rax         # rax *= n
    add %r11, %rax          # rax += j
    
    movsd (%rdx, %rax, 8), %xmm1    # xmm1 = A[i*n + j]
    mulsd (%rcx, %r11, 8), %xmm1   # xmm1 *= x[j]
    addsd (%r9, %r10, 8), %xmm1    # xmm1 += tmp[i]
    movsd %xmm1, (%r9, %r10, 8)    # tmp[i] = xmm1
    
    inc %r11
    jmp inner_loop1
    
inner_loop1_done:
    # Inner loop 2: accumulate y[j] += A[i*n + j] * tmp[i]
    xor %r11, %r11          # j = 0
    movsd (%r9, %r10, 8), %xmm2     # xmm2 = tmp[i]
    
inner_loop2:
    cmp %rsi, %r11          # j < n?
    jge inner_loop2_done
    
    # Calculate index: A[i*n + j]
    mov %r10, %rax          # rax = i
    imul %rsi, %rax         # rax *= n
    add %r11, %rax          # rax += j
    
    movsd (%rdx, %rax, 8), %xmm1    # xmm1 = A[i*n + j]
    mulsd %xmm2, %xmm1             # xmm1 *= tmp[i]
    addsd (%r8, %r11, 8), %xmm1     # xmm1 += y[j]
    movsd %xmm1, (%r8, %r11, 8)     # y[j] = xmm1
    
    inc %r11
    jmp inner_loop2
    
inner_loop2_done:
    inc %r10
    jmp outer_loop
    
done:
    ret
