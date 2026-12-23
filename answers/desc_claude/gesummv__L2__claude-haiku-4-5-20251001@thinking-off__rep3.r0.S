.globl gesummv

.text
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    movsd %xmm0, -8(%rsp)   # Save alpha on stack
    movsd %xmm1, -16(%rsp)  # Save beta on stack
    sub $16, %rsp
    mov %rsi, %r13          # r13 = A
    mov %rdx, %r14          # r14 = B
    mov %rcx, %r15          # r15 = tmp
    mov %r8, %rbx           # rbx = x
    mov %r9, %r10           # r10 = y
    
    # Compute tmp = A * x
    xor %r11, %r11          # i = 0
.loop_i:
    cmp %r12, %r11
    jge .done_tmp
    
    pxor %xmm2, %xmm2       # sum = 0.0
    xor %rcx, %rcx          # j = 0
    
.loop_j:
    cmp %r12, %rcx
    jge .done_j
    
    # Load A[i*n + j]
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    # Load x[j]
    movsd (%rbx, %rcx, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp .loop_j
    
.done_j:
    # Store tmp[i]
    movsd %xmm2, (%r15, %r11, 8)
    
    inc %r11
    jmp .loop_i
    
.done_tmp:
    # Now compute y = alpha * tmp + beta * B * x
    xor %r11, %r11          # i = 0
    
.loop_i2:
    cmp %r12, %r11
    jge .done_all
    
    # Load alpha
    movsd 8(%rsp), %xmm0
    # Load tmp[i]
    movsd (%r15, %r11, 8), %xmm2
    # y_part1 = alpha * tmp[i]
    mulsd %xmm2, %xmm0
    
    # Now compute B[i] * x
    pxor %xmm3, %xmm3       # sum = 0.0
    xor %rcx, %rcx          # j = 0
    
.loop_j2:
    cmp %r12, %rcx
    jge .done_j2
    
    # Load B[i*n + j]
    mov %r11, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r14, %rax, 8), %xmm4
    
    # Load x[j]
    movsd (%rbx, %rcx, 8), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rcx
    jmp .loop_j2
    
.done_j2:
    # Load beta
    movsd (%rsp), %xmm1
    # y_part2 = beta * B[i] * x
    mulsd %xmm3, %xmm1
    
    # y[i] = alpha * tmp[i] + beta * (B * x)[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %r11, 8)
    
    inc %r11
    jmp .loop_i2
    
.done_all:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
