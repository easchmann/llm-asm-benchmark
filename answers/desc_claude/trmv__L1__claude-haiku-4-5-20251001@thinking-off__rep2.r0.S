.globl trmv

trmv:
    # Arguments:
    # rdi = n
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to output vector)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .exit
    
    # rax will be used for row index i
    xor %rax, %rax
    
.row_loop:
    # Process row i
    # rax = i
    cmp %rax, %rdi
    jle .exit
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0
    
    # rbx will be column index j
    xor %rbx, %rbx
    
.col_loop:
    # Process column j in row i
    # rbx = j, rax = i
    cmp %rbx, %rax
    jl .col_loop_end
    
    # Calculate offset: i*n + j
    # offset = i*n + j
    mov %rax, %r8
    imul %rdi, %r8          # r8 = i*n
    add %rbx, %r8           # r8 = i*n + j
    
    # Load L[i][j] = L[i*n + j]
    movsd (%rsi, %r8, 8), %xmm1
    
    # Load x[j]
    movsd (%rdx, %rbx, 8), %xmm2
    
    # Multiply L[i][j] * x[j]
    mulsd %xmm2, %xmm1
    
    # Add to sum
    addsd %xmm1, %xmm0
    
    # Increment j
    inc %rbx
    jmp .col_loop
    
.col_loop_end:
    # Store y[i] = sum
    movsd %xmm0, (%rcx, %rax, 8)
    
    # Increment i
    inc %rax
    jmp .row_loop
    
.exit:
    ret
