.globl trmv
trmv:
    # Arguments:
    # rdi = n (matrix size)
    # rsi = L (pointer to lower triangular matrix)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    
    xorq %r8, %r8              # i = 0
    
.Louter:
    cmpq %rdi, %r8             # if i >= n
    jge .Ldone                 # exit outer loop
    
    pxor %xmm0, %xmm0          # sum = 0.0 (accumulator for y[i])
    xorq %r9, %r9              # j = 0
    
.Linner:
    cmpq %r8, %r9              # if j > i
    jg .Linner_done            # exit inner loop
    
    # Calculate offset for L[i*n + j]
    movq %r8, %r10
    imulq %rdi, %r10           # r10 = i * n
    addq %r9, %r10             # r10 = i*n + j
    
    # Load L[i*n+j] and x[j], multiply, and accumulate
    movsd (%rsi, %r10, 8), %xmm1   # xmm1 = L[i*n+j]
    mulsd (%rdx, %r9, 8), %xmm1    # xmm1 *= x[j]
    addsd %xmm1, %xmm0             # sum += xmm1
    
    incq %r9                   # j++
    jmp .Linner
    
.Linner_done:
    # Store y[i] = sum
    movsd %xmm0, (%rcx, %r8, 8)
    
    incq %r8                   # i++
    jmp .Louter
    
.Ldone:
    ret
