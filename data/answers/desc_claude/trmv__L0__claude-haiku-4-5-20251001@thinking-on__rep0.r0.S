.globl trmv
.type trmv, @function
trmv:
    # Arguments:
    #   rdi = n
    #   rsi = L (pointer to matrix, row-major)
    #   rdx = x (pointer to input vector)
    #   rcx = y (pointer to output vector)
    
    xor %r8, %r8        # i = 0
    
.Louter:
    cmp %rdi, %r8       # compare i with n
    jge .Ldone          # if i >= n, exit
    
    xorpd %xmm0, %xmm0  # sum = 0.0
    xor %r9, %r9        # j = 0
    
.Linner:
    cmp %r8, %r9        # compare j with i
    ja .Linner_done     # if j > i, exit inner loop
    
    # Compute address of L[i*n + j]
    mov %r8, %rax
    imul %rdi, %rax     # rax = i * n
    add %r9, %rax       # rax = i * n + j
    
    # Load L[i*n + j], multiply by x[j], and accumulate
    movsd (%rsi,%rax,8), %xmm1  # xmm1 = L[i*n + j]
    mulsd (%rdx,%r9,8), %xmm1   # xmm1 *= x[j]
    addsd %xmm1, %xmm0          # sum += xmm1
    
    inc %r9             # j++
    jmp .Linner
    
.Linner_done:
    # Store y[i] = sum
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8             # i++
    jmp .Louter
    
.Ldone:
    ret
