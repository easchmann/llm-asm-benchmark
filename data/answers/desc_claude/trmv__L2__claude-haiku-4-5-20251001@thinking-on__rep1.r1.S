.globl trmv
.align 16
trmv:
    # Compute y = L*x where L is a lower triangular n x n matrix
    # rdi = n (number of rows/columns)
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to result vector)
    
    pushq %rbx              # Save callee-saved register
    
    testq %rdi, %rdi        # Check if n > 0
    jle .Ldone
    
    xorq %r8, %r8           # i = 0 (row counter)
    movq %rsi, %rax         # rax points to L[i][0]
    
    movq %rdi, %r10
    shlq $3, %r10           # r10 = n * 8 (row stride in bytes)
    
.Louter_loop:
    cmpq %rdi, %r8          # while i < n
    jge .Ldone
    
    # Initialize accumulator and column counter
    xorpd %xmm0, %xmm0      # sum = 0
    xorq %r9, %r9           # j = 0 (column counter)
    movq %rdx, %r11         # r11 points to x[j]
    movq %rax, %rbx         # rbx points to L[i][j]
    
.Linner_loop:
    cmpq %r8, %r9           # compare j with i
    jg .Lstore_result       # jump if j > i (loop while j <= i)
    
    # Load L[i][j] and x[j]
    movsd (%rbx), %xmm1     # xmm1 = L[i][j]
    movsd (%r11), %xmm2     # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1      # xmm1 *= xmm2
    addsd %xmm1, %xmm0      # xmm0 += xmm1
    
    # Advance pointers
    addq $8, %rbx           # Move to L[i][j+1]
    addq $8, %r11           # Move to x[j+1]
    incq %r9                # j++
    jmp .Linner_loop
    
.Lstore_result:
    # Store y[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    # Move to next row
    addq %r10, %rax         # rax points to L[i+1][0]
    incq %r8                # i++
    jmp .Louter_loop
    
.Ldone:
    popq %rbx
    ret
