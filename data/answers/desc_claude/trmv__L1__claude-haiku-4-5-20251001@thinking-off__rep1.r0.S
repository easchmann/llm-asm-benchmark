.globl trmv
trmv:
    # rdi = n
    # rsi = L (pointer)
    # rdx = x (pointer)
    # rcx = y (pointer)
    
    # Handle edge case: n <= 0
    test    %rdi, %rdi
    jle     .return
    
    # Save callee-saved registers we'll use
    push    %rbx
    push    %r12
    
    # r12 = n
    mov     %rdi, %r12
    
    # rbx = 0 (loop counter for row i)
    xor     %rbx, %rbx
    
.row_loop:
    # Check if we've processed all rows
    cmp     %rbx, %r12
    jle     .done_rows
    
    # Compute y[i] = sum of L[i][j] * x[j] for j = 0..i
    
    # Use XMM0 for accumulator (as double = 64-bit float)
    xorpd   %xmm0, %xmm0
    
    # r8 = 0 (loop counter for column j)
    xor     %r8, %r8
    
.col_loop:
    # Check if j > i
    cmp     %rbx, %r8
    jg      .col_done
    
    # Load L[i][j]
    # L[i][j] is at offset (i*n + j)*8 in the L array
    mov     %rbx, %r9
    imul    %r12, %r9           # r9 = i*n
    add     %r8, %r9            # r9 = i*n + j
    movsd   (%rsi, %r9, 8), %xmm1
    
    # Load x[j]
    movsd   (%rdx, %r8, 8), %xmm2
    
    # Multiply L[i][j] * x[j]
    mulsd   %xmm2, %xmm1
    
    # Add to accumulator
    addsd   %xmm1, %xmm0
    
    # Increment j
    inc     %r8
    jmp     .col_loop
    
.col_done:
    # Store y[i] = xmm0
    movsd   %xmm0, (%rcx, %rbx, 8)
    
    # Increment i
    inc     %rbx
    jmp     .row_loop
    
.done_rows:
    # Restore callee-saved registers
    pop     %r12
    pop     %rbx
    
.return:
    ret
