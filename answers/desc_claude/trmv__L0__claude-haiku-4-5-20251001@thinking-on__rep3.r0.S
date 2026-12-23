.globl trmv

trmv:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    xorq %r8, %r8           # i = 0
    
.outer_loop:
    cmpq %rdi, %r8          # if i >= n
    jge .end                # exit
    
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    
    # Compute base address of row i: &L[i*n]
    movq %r8, %r10
    imulq %rdi, %r10        # r10 = i*n
    leaq (%rsi, %r10, 8), %r11  # r11 = &L[i*n] (address of first element in row i)
    
    xorq %r9, %r9           # j = 0
    
.inner_loop:
    cmpq %r8, %r9           # if j > i
    jg .inner_end           # exit inner loop
    
    # Load L[i*n+j]
    movsd (%r11, %r9, 8), %xmm1
    
    # Load x[j]
    movsd (%rdx, %r9, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1      # xmm1 = L[i*n+j] * x[j]
    addsd %xmm1, %xmm0      # accumulator += xmm1
    
    incq %r9                # j++
    jmp .inner_loop
    
.inner_end:
    # Store y[i]
    movsd %xmm0, (%rcx, %r8, 8)
    
    incq %r8                # i++
    jmp .outer_loop
    
.end:
    ret
