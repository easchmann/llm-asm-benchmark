.globl trmv
.section .text
trmv:
    # Arguments (System V x86-64 ABI):
    # rdi = n
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to input vector)
    # rcx = y (pointer to output vector)
    
    test %rdi, %rdi
    jle .Ldone
    
    xor %r8, %r8        # i = 0
    
.Louter:
    cmp %r8, %rdi       # compare i with n
    jle .Ldone          # exit if i >= n
    
    pxor %xmm0, %xmm0   # sum = 0.0
    
    # Compute pointer to start of row i: &L[i*n]
    mov %r8, %r10
    imul %rdi, %r10     # r10 = i * n
    lea (%rsi,%r10,8), %r10  # r10 = L + (i*n)*8
    
    xor %r9, %r9        # j = 0
    
.Linner:
    cmp %r8, %r9        # compare j with i
    jg .Linner_done     # exit if j > i
    
    # Load L[i*n + j] (at r10 + j*8)
    movsd (%r10,%r9,8), %xmm1
    
    # Load x[j]
    movsd (%rdx,%r9,8), %xmm2
    
    # Accumulate: sum += L[i*n + j] * x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9             # j++
    jmp .Linner
    
.Linner_done:
    # Store y[i] = sum
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8             # i++
    jmp .Louter
    
.Ldone:
    ret
