.globl gesummv

gesummv:
    pushq %r12          # Preserve r12 (callee-saved)
    
    xorq %rax, %rax     # i = 0
    
.loop_i:
    cmpq %rdi, %rax
    jge .done
    
    xorpd %xmm2, %xmm2  # sum_A = 0
    xorpd %xmm3, %xmm3  # sum_B = 0
    
    # Compute base index for row i: i * n
    movq %rax, %r10
    imulq %rdi, %r10
    
    xorq %r11, %r11     # j = 0
    
.loop_j:
    cmpq %rdi, %r11
    jge .j_done
    
    # Compute linear index: i*n + j (in r12)
    movq %r10, %r12
    addq %r11, %r12
    
    # Load A[i,j]
    movsd (%rsi, %r12, 8), %xmm4
    
    # Load B[i,j]
    movsd (%rdx, %r12, 8), %xmm5
    
    # Load x[j]
    movsd (%r8, %r11, 8), %xmm6
    
    # sum_A += A[i,j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # sum_B += B[i,j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    incq %r11
    jmp .loop_j
    
.j_done:
    # tmp[i] = alpha * sum_A
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, (%rcx, %rax, 8)
    
    # y[i] = tmp[i] + beta * sum_B
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r9, %rax, 8)
    
    incq %rax
    jmp .loop_i
    
.done:
    popq %r12
    ret
