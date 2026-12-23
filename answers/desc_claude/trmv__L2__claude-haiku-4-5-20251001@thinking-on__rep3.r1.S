.globl trmv
.type trmv, @function
trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    testq %rdi, %rdi
    jle .Lreturn
    
    xorq %r8, %r8          # i = 0
    
.Lrow_loop:
    cmpq %rdi, %r8
    jge .Lreturn
    
    xorpd %xmm0, %xmm0   # sum = 0.0
    
    # Compute row base offset i*n (in elements, not bytes)
    movq %r8, %r10
    imulq %rdi, %r10       # r10 = i*n
    
    xorq %r9, %r9          # j = 0
    
.Lcol_loop:
    cmpq %r8, %r9
    jg .Lcol_done
    
    # Calculate offset in elements: i*n + j
    leaq (%r10, %r9), %rax
    
    # Load L[i*n+j] and x[j], multiply and accumulate
    movsd (%rsi, %rax, 8), %xmm1    # xmm1 = L[i*n+j]
    mulsd (%rdx, %r9, 8), %xmm1     # xmm1 *= x[j]
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    incq %r9
    jmp .Lcol_loop
    
.Lcol_done:
    movsd %xmm0, (%rcx, %r8, 8)
    
    incq %r8
    jmp .Lrow_loop
    
.Lreturn:
    ret
