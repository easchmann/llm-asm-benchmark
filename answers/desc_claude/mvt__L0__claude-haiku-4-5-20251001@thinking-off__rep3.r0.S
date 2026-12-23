    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    # Save y_2 and A
    mov %r8, %rbx    # rbx = y_2
    mov %r9, %r10    # r10 = A
    
    # First loop: x1[i] = x1[i] + A[i*n + j] * y_1[j]
    xor %r11, %r11   # i = 0
.L1_outer:
    cmp %r11, %r12
    jle .L1_done
    
    # Load x1[i]
    mov %r11, %rax
    imul $8, %rax
    movsd (%r13, %rax), %xmm0  # xmm0 = x1[i]
    
    xor %rcx, %rcx   # j = 0
.L1_inner:
    cmp %rcx, %r12
    jle .L1_inner_done
    
    # A[i*n + j] offset
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    imul $8, %rax
    movsd (%r10, %rax), %xmm1  # xmm1 = A[i*n + j]
    
    # y_1[j]
    mov %rcx, %rax
    imul $8, %rax
    movsd (%r15, %rax), %xmm2  # xmm2 = y_1[j]
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L1_inner
    
.L1_inner_done:
    # Store x1[i]
    mov %r11, %rax
    imul $8, %rax
    movsd %xmm0, (%r13, %rax)
    
    inc %r11
    jmp .L1_outer
    
.L1_done:
    
    # Second loop: x2[i] = x2[i] + A[j*n + i] * y_2[j]
    xor %r11, %r11   # i = 0
.L2_outer:
    cmp %r11, %r12
    jle .L2_done
    
    # Load x2[i]
    mov %r11, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm0  # xmm0 = x2[i]
    
    xor %rcx, %rcx   # j = 0
.L2_inner:
    cmp %rcx, %r12
    jle .L2_inner_done
    
    # A[j*n + i] offset
    mov %rcx, %rax
    imul %r12, %rax
    add %r11, %rax
    imul $8, %rax
    movsd (%r10, %rax), %xmm1  # xmm1 = A[j*n + i]
    
    # y_2[j]
    mov %rcx, %rax
    imul $8, %rax
    movsd (%rbx, %rax), %xmm2  # xmm2 = y_2[j]
    
    # xmm0 += xmm1 * xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .L2_inner
    
.L2_inner_done:
    # Store x2[i]
    mov %r11, %rax
    imul $8, %rax
    movsd %xmm0, (%r14, %rax)
    
    inc %r11
    jmp .L2_outer
    
.L2_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
