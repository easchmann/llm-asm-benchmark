.globl gesummv
gesummv:
    push %r12
    
    movq 16(%rsp), %rax  # rax = y
    xor %r10, %r10       # r10 = i = 0
    
loop_i:
    cmp %rdi, %r10
    jge done
    
    pxor %xmm2, %xmm2    # tmp[i] accumulator = 0
    pxor %xmm3, %xmm3    # y_temp[i] accumulator = 0
    
    xor %r12, %r12       # r12 = j = 0
    
loop_j:
    cmp %rdi, %r12
    jge end_loop_j
    
    # Calculate index i*n + j
    mov %r10, %r11
    imul %rdi, %r11
    add %r12, %r11
    
    # Load x[j]
    movsd (%r9,%r12,8), %xmm4
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd (%rdx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    # y[i] += B[i*n + j] * x[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r12
    jmp loop_j
    
end_loop_j:
    # Store tmp[i]
    movsd %xmm2, (%r8,%r10,8)
    
    # Calculate y[i] = alpha * tmp[i] + beta * y_temp[i]
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5
    
    addsd %xmm5, %xmm4
    
    # Store y[i]
    movsd %xmm4, (%rax,%r10,8)
    
    inc %r10
    jmp loop_i
    
done:
    pop %r12
    ret
