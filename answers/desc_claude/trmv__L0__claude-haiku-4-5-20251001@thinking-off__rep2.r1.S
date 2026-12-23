.globl trmv
.text
trmv:
    # Arguments (System V calling convention):
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)
    
    # Handle edge case where n <= 0
    cmp $0, %rdi
    jle .done
    
    # We'll iterate through rows i from 0 to n-1
    # rax will be our row index i
    xor %rax, %rax
    
.row_loop:
    # Process row i
    # Initialize y[i] = 0.0
    xorpd %xmm0, %xmm0
    
    # Inner loop: sum L[i*n+j] * x[j] for j from 0 to i
    xor %r8, %r8          # j = 0
    
.col_loop:
    # Check if j <= i
    cmp %rax, %r8
    jg .col_loop_end
    
    # Calculate L[i*n+j] index
    # i*n + j = rax*rdi + r8
    mov %rax, %r9
    imul %rdi, %r9        # r9 = i * n
    add %r8, %r9          # r9 = i * n + j
    
    # Load L[i*n+j]
    movsd (%rsi, %r9, 8), %xmm1
    
    # Load x[j]
    movsd (%rdx, %r8, 8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Increment j
    inc %r8
    jmp .col_loop
    
.col_loop_end:
    # Store y[i] = xmm0
    movsd %xmm0, (%rcx, %rax, 8)
    
    # Move to next row
    inc %rax
    cmp %rdi, %rax
    jl .row_loop
    
.done:
    ret
