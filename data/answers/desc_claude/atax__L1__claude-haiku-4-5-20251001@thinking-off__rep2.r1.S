.globl atax

.text
atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8 = y
    # r9 = tmp
    
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = m, r13 = n, r14 = A, r15 = x
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    # r8 = y, r9 = tmp (already in place)
    
    # Check if m or n is 0
    test %r12, %r12
    jz .Lend
    test %r13, %r13
    jz .Lend
    
    # Initialize y to 0
    xorpd %xmm0, %xmm0
    xor %rbx, %rbx
.Linit_y:
    cmp %rbx, %r13
    jge .Linit_y_done
    movsd %xmm0, (%r8, %rbx, 8)
    add $1, %rbx
    jmp .Linit_y
    
.Linit_y_done:
    # Main loop over rows i
    xor %r10, %r10          # i = 0
    
.Lrow_loop:
    cmp %r10, %r12
    jge .Lend
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    xorpd %xmm0, %xmm0     # sum = 0
    xor %rbx, %rbx          # j = 0
    
.Linner_sum:
    cmp %rbx, %r13
    jge .Linner_sum_done
    
    # A[i][j] = A[i*n + j] = A[(i*n+j)*8]
    mov %r10, %rax
    imul %r13, %rax         # i*n
    add %rbx, %rax          # i*n + j
    movsd (%r14, %rax, 8), %xmm1  # load A[i][j]
    movsd (%r15, %rbx, 8), %xmm2  # load x[j]
    mulsd %xmm2, %xmm1     # A[i][j] * x[j]
    addsd %xmm1, %xmm0     # sum += A[i][j] * x[j]
    
    add $1, %rbx
    jmp .Linner_sum
    
.Linner_sum_done:
    # Store tmp[i]
    movsd %xmm0, (%r9, %r10, 8)
    
    # Now update y: for each j, y[j] += A[i][j] * tmp[i]
    xor %rbx, %rbx          # j = 0
    
.Lcolumn_loop:
    cmp %rbx, %r13
    jge .Lcolumn_loop_done
    
    # A[i][j] = A[i*n + j]
    mov %r10, %rax
    imul %r13, %rax
    add %rbx, %rax
    movsd (%r14, %rax, 8), %xmm1  # load A[i][j]
    movsd (%r9, %r10, 8), %xmm2   # load tmp[i]
    mulsd %xmm2, %xmm1            # A[i][j] * tmp[i]
    movsd (%r8, %rbx, 8), %xmm3   # load y[j]
    addsd %xmm1, %xmm3            # y[j] + A[i][j] * tmp[i]
    movsd %xmm3, (%r8, %rbx, 8)   # store y[j]
    
    add $1, %rbx
    jmp .Lcolumn_loop
    
.Lcolumn_loop_done:
    add $1, %r10
    jmp .Lrow_loop
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
