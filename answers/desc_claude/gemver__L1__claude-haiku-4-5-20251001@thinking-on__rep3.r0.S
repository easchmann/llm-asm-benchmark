.text
.globl gemver

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp         # Allocate space for alpha and beta
    
    # Parameters per System V x86-64 ABI:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # rbp+16 = w
    # rbp+24 = x
    # rbp+32 = y
    # rbp+40 = z
    
    # Save alpha and beta to stack
    movsd %xmm0, -16(%rbp)  # alpha
    movsd %xmm1, -8(%rbp)   # beta
    
    # Load pointers from stack
    mov 16(%rbp), %r10  # w
    mov 24(%rbp), %r11  # x
    mov 32(%rbp), %r12  # y
    mov 40(%rbp), %r13  # z
    
    # Step 1: Update A
    # A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    xor %rax, %rax       # i = 0
.L_loop_i1:
    cmp %rdi, %rax
    jae .L_step2
    
    xor %rbx, %rbx       # j = 0
.L_loop_j1:
    cmp %rdi, %rbx
    jae .L_next_i1
    
    # Calculate A[i][j] index: (i*n + j)
    mov %rax, %r14
    imul %rdi, %r14
    add %rbx, %r14
    
    # Load current A[i][j]
    movsd (%rsi, %r14, 8), %xmm2
    
    # Add u1[i] * v1[j]
    movsd (%rdx, %rax, 8), %xmm3
    movsd (%rcx, %rbx, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Add u2[i] * v2[j]
    movsd (%r8, %rax, 8), %xmm3
    movsd (%r9, %rbx, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Store updated A[i][j]
    movsd %xmm2, (%rsi, %r14, 8)
    
    inc %rbx
    jmp .L_loop_j1
    
.L_next_i1:
    inc %rax
    jmp .L_loop_i1
    
.L_step2:
    # Step 2: Update x (first part)
    # x[i] += beta * sum_j(A[j][i] * y[j])
    xor %rax, %rax       # i = 0
.L_loop_i2:
    cmp %rdi, %rax
    jae .L_step3
    
    xorpd %xmm2, %xmm2   # sum = 0
    xor %rbx, %rbx       # j = 0
.L_loop_j2:
    cmp %rdi, %rbx
    jae .L_next_i2
    
    # Calculate A[j][i] index: (j*n + i)
    mov %rbx, %r14
    imul %rdi, %r14
    add %rax, %r14
    
    # Load A[j][i] and y[j], multiply and add to sum
    movsd (%rsi, %r14, 8), %xmm3
    movsd (%r12, %rbx, 8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %rbx
    jmp .L_loop_j2
    
.L_next_i2:
    # Multiply sum by beta and add to x[i]
    movsd -8(%rbp), %xmm1
    mulsd %xmm1, %xmm2
    movsd (%r11, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11, %rax, 8)
    
    inc %rax
    jmp .L_loop_i2
    
.L_step3:
    # Step 3: Update x (second part)
    # x[i] += z[i]
    xor %rax, %rax
.L_loop_i3:
    cmp %rdi, %rax
    jae .L_step4
    
    movsd (%r11, %rax, 8), %xmm2
    movsd (%r13, %rax, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r11, %rax, 8)
    
    inc %rax
    jmp .L_loop_i3
    
.L_step4:
    # Step 4: Update w
    # w[i] += alpha * sum_j(A[i][j] * x[j])
    xor %rax, %rax       # i = 0
.L_loop_i4:
    cmp %rdi, %rax
    jae .L_done
    
    xorpd %xmm2, %xmm2   # sum = 0
    xor %rbx, %rbx       # j = 0
.L_loop_j4:
    cmp %rdi, %rbx
    jae .L_next_i4
    
    # Calculate A[i][j] index: (i*n + j)
    mov %rax, %r14
    imul %rdi, %r14
    add %rbx, %r14
    
    # Load A[i][j] and x[j], multiply and add to sum
    movsd (%rsi, %r14, 8), %xmm3
    movsd (%r11, %rbx, 8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %rbx
    jmp .L_loop_j4
    
.L_next_i4:
    # Multiply sum by alpha and add to w[i]
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    movsd (%r10, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r10, %rax, 8)
    
    inc %rax
    jmp .L_loop_i4
    
.L_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
