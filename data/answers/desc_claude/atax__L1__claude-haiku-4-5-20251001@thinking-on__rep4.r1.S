.globl atax
atax:
    push %rbx
    push %r12
    
    # Arguments:
    # rdi = m (rows)
    # rsi = n (cols) 
    # rdx = A (matrix, row-major)
    # rcx = x (vector of size n)
    # r8 = y (output vector of size n)
    # r9 = tmp (scratch vector of size m)
    
    # Initialize y to 0
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.zero_y:
    cmp %rax, %rsi
    jge .zero_y_done
    movsd %xmm0, (%r8, %rax, 8)
    add $1, %rax
    jmp .zero_y
    
.zero_y_done:
    test %rdi, %rdi
    jz .done
    
    xor %r10, %r10        # i = 0
    
.for_i:
    cmp %r10, %rdi
    jge .done
    
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    mov %r10, %r12
    imul %rsi, %r12       # r12 = i * n
    
    xorpd %xmm0, %xmm0   # accumulator for dot product
    xor %r11, %r11        # j = 0
    
.dot_loop:
    cmp %r11, %rsi
    jge .dot_done
    
    mov %r12, %rax
    add %r11, %rax        # rax = i*n + j
    
    movsd (%rdx, %rax, 8), %xmm1   # A[i][j]
    movsd (%rcx, %r11, 8), %xmm2   # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %r11
    jmp .dot_loop
    
.dot_done:
    movsd %xmm0, (%r9, %r10, 8)    # tmp[i] = result
    
    # Update y[j] += A[i][j] * tmp[i] for all j
    movsd (%r9, %r10, 8), %xmm2    # load tmp[i]
    
    xor %r11, %r11        # j = 0
    
.y_loop:
    cmp %r11, %rsi
    jge .y_loop_done
    
    mov %r12, %rax
    add %r11, %rax        # rax = i*n + j
    
    movsd (%rdx, %rax, 8), %xmm1   # A[i][j]
    movsd (%r8, %r11, 8), %xmm3    # y[j]
    mulsd %xmm2, %xmm1             # A[i][j] * tmp[i]
    addsd %xmm3, %xmm1             # + y[j]
    movsd %xmm1, (%r8, %r11, 8)    # y[j] = result
    
    add $1, %r11
    jmp .y_loop
    
.y_loop_done:
    add $1, %r10
    jmp .for_i
    
.done:
    pop %r12
    pop %rbx
    ret
