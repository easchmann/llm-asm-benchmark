.globl trmv
trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    test %rdi, %rdi
    jle .done
    
    xor %r8, %r8         # i = 0
    
.row_loop:
    cmp %rdi, %r8
    jge .done
    
    pxor %xmm0, %xmm0    # sum = 0.0
    xor %r9, %r9         # j = 0
    
.col_loop:
    cmp %r8, %r9
    jg .col_loop_end
    
    # Calculate index: i*n + j
    mov %r8, %r10
    imul %rdi, %r10      # r10 = i*n
    add %r9, %r10        # r10 = i*n + j
    
    # Load L[i*n + j] and x[j]
    movsd (%rsi, %r10, 8), %xmm1
    movsd (%rdx, %r9, 8), %xmm2
    
    # Compute product and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r9
    jmp .col_loop
    
.col_loop_end:
    # Store y[i]
    movsd %xmm0, (%rcx, %r8, 8)
    
    inc %r8
    jmp .row_loop
    
.done:
    ret
