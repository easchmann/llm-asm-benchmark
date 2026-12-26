.text
.globl atax

atax:
    # Function arguments (System V x86-64 calling convention):
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to vector of length n)
    # r8 = y (pointer to vector of length n, output)
    # r9 = tmp (pointer to vector of length m, temporary)
    
    push %r12
    
    # Initialize y[j] = 0.0 for j = 0 to n-1
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.L_init_y:
    cmp %rsi, %rax
    jge .L_init_y_end
    movsd %xmm0, (%r8, %rax, 8)
    add $1, %rax
    jmp .L_init_y
    
.L_init_y_end:
    # Main outer loop: for i = 0 to m-1
    xor %r10, %r10
    
.L_outer:
    cmp %rdi, %r10
    jge .L_outer_end
    
    # tmp[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %r10, 8)
    
    # Precompute i*n for reuse in inner loops
    mov %r10, %r12
    imul %rsi, %r12
    
    # Inner loop 1: tmp[i] += A[i*n + j] * x[j] for j = 0 to n-1
    xor %r11, %r11
    xorpd %xmm1, %xmm1
    
.L_inner1:
    cmp %rsi, %r11
    jge .L_inner1_end
    
    # Calculate offset: i*n + j
    mov %r12, %rax
    add %r11, %rax
    
    movsd (%rdx, %rax, 8), %xmm2
    movsd (%rcx, %r11, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r11
    jmp .L_inner1
    
.L_inner1_end:
    movsd %xmm1, (%r9, %r10, 8)
    
    # Inner loop 2: y[j] += A[i*n + j] * tmp[i] for j = 0 to n-1
    xor %r11, %r11
    movsd (%r9, %r10, 8), %xmm2
    
.L_inner2:
    cmp %rsi, %r11
    jge .L_inner2_end
    
    # Calculate offset: i*n + j
    mov %r12, %rax
    add %r11, %rax
    
    movsd (%rdx, %rax, 8), %xmm3
    mulsd %xmm2, %xmm3
    addsd (%r8, %r11, 8), %xmm3
    movsd %xmm3, (%r8, %r11, 8)
    
    add $1, %r11
    jmp .L_inner2
    
.L_inner2_end:
    add $1, %r10
    jmp .L_outer
    
.L_outer_end:
    pop %r12
    ret
