.globl trmv

trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    xor %rax, %rax          # i = 0
    
.loop_i:
    cmp %rax, %rdi          # if (i >= n)
    jle .done               #   exit
    
    xorpd %xmm0, %xmm0      # y[i] accumulator = 0.0
    xor %r8, %r8            # j = 0
    
.loop_j:
    cmp %r8, %rax           # if (j > i)
    jl .end_inner           #   exit inner loop
    
    # Compute index for L[i*n + j]
    mov %rax, %r9
    imul %rdi, %r9          # r9 = i * n
    add %r8, %r9            # r9 = i*n + j
    
    # y[i] += L[i*n + j] * x[j]
    movsd (%rsi,%r9,8), %xmm1
    mulsd (%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .loop_j
    
.end_inner:
    # Store y[i]
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %rax
    jmp .loop_i
    
.done:
    ret
