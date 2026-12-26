.globl gesummv
.p2align 4
gesummv:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp           # Allocate space for alpha and beta (16 bytes) + alignment
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    mov %rdi, %r12          # n in r12
    mov %rsi, %r13          # A in r13
    mov %rdx, %r14          # B in r14
    mov %rcx, %r15          # tmp in r15
    mov %r8, %rbx           # x in rbx
    # r9 already has y
    movsd %xmm0, -8(%rbp)   # save alpha
    movsd %xmm1, -16(%rbp)  # save beta
    
    xor %r10, %r10          # i = 0 (row counter)
    
.loop_row:
    cmp %r10, %r12
    jle .done
    
    # Compute tmp[i] = sum of A[i][j] * x[j]
    xorpd %xmm2, %xmm2     # sum_tmp = 0.0
    xor %r11, %r11          # j = 0
    
.loop_a:
    cmp %r11, %r12
    jle .done_a
    
    # A[i][j] is at A + (i*n + j)*8
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm3   # xmm3 = A[i][j]
    
    # x[j] is at x + j*8
    mov %r11, %rax
    shl $3, %rax
    movsd (%rbx, %rax), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_a
    
.done_a:
    # Store tmp[i]
    mov %r10, %rax
    shl $3, %rax
    movsd %xmm2, (%r15, %rax)
    
    # Compute y[i] = sum of B[i][j] * x[j]
    xorpd %xmm2, %xmm2     # sum_y = 0.0
    xor %r11, %r11          # j = 0
    
.loop_b:
    cmp %r11, %r12
    jle .done_b
    
    # B[i][j] is at B + (i*n + j)*8
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm3   # xmm3 = B[i][j]
    
    # x[j] is at x + j*8
    mov %r11, %rax
    shl $3, %rax
    movsd (%rbx, %rax), %xmm4   # xmm4 = x[j]
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r11
    jmp .loop_b
    
.done_b:
    # y[i] = alpha * tmp[i] + beta * y[i]
    mov %r10, %rax
    shl $3, %rax
    
    movsd (%r15, %rax), %xmm3   # xmm3 = tmp[i]
    movsd -8(%rbp), %xmm4       # xmm4 = alpha
    mulsd %xmm4, %xmm3
    
    movsd -16(%rbp), %xmm4      # xmm4 = beta
    mulsd %xmm2, %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm3, (%r9, %rax)    # y[i] = result
    
    inc %r10
    jmp .loop_row
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
