.globl gesummv
.type gesummv, @function

gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = B
    # r8 = tmp
    # r9 = x
    # [rsp+8] = y
    
    cmp $0, %rdi
    jle .L_end
    
    mov 8(%rsp), %r10        # r10 = y pointer
    
    xor %r11, %r11           # i = 0
    
.L_outer_loop:
    cmp %r11, %rdi
    jge .L_end
    
    # Initialize tmp[i] and y[i] to 0
    xorpd %xmm2, %xmm2       # tmp accumulator
    xorpd %xmm3, %xmm3       # y accumulator
    
    xor %r12, %r12           # j = 0
    
.L_inner_loop:
    cmp %r12, %rdi
    jge .L_inner_done
    
    # Calculate A[i*n + j] address
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    shl $3, %rax
    
    # Load x[j]
    movsd (%r9, %r12, 8), %xmm4
    
    # Load A[i*n + j] and multiply by x[j], add to tmp accumulator
    movsd (%rdx, %rax), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # Load B[i*n + j] and multiply by x[j], add to y accumulator
    movsd (%rcx, %rax), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r12
    jmp .L_inner_loop
    
.L_inner_done:
    # Store tmp[i]
    mov %r11, %rax
    shl $3, %rax
    movsd %xmm2, (%r8, %rax)
    
    # Calculate y[i] = alpha * tmp[i] + beta * y[i]
    movsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5      # xmm5 = alpha * tmp[i]
    movsd %xmm3, %xmm6
    mulsd %xmm1, %xmm6      # xmm6 = beta * y[i]
    addsd %xmm6, %xmm5      # xmm5 = alpha * tmp[i] + beta * y[i]
    
    movsd %xmm5, (%r10, %rax)  # y[i] = result
    
    inc %r11
    jmp .L_outer_loop
    
.L_end:
    ret
