.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments:
    # rdi: n
    # xmm0: alpha
    # xmm1: beta
    # rdx: A
    # rcx: B
    # r8: tmp
    # r9: x
    # 8(%rsp): y
    
    mov 8(%rsp), %r10    # y pointer
    
    xor %r11, %r11       # i = 0
    
.outer:
    cmp %rdi, %r11
    jge .done
    
    # Initialize accumulators
    pxor %xmm2, %xmm2    # tmp_sum
    pxor %xmm3, %xmm3    # y_sum
    
    xor %r12, %r12       # j = 0
    
.inner:
    cmp %rdi, %r12
    jge .inner_end
    
    # Compute index: i*n + j
    mov %r11, %rax
    imul %rdi, %rax      # i*n
    add %r12, %rax       # i*n + j
    
    # Load A[i*n+j], B[i*n+j], x[j]
    movsd (%rdx, %rax, 8), %xmm4   # A[i*n+j]
    movsd (%rcx, %rax, 8), %xmm5   # B[i*n+j]
    movsd (%r9, %r12, 8), %xmm6    # x[j]
    
    # tmp_sum += A[i*n+j] * x[j]
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm2
    
    # y_sum += B[i*n+j] * x[j]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r12
    jmp .inner
    
.inner_end:
    # Store tmp[i] = tmp_sum
    mov %r11, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    # y[i] = alpha * tmp_sum + beta * y_sum
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4   # alpha * tmp_sum
    
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5   # beta * y_sum
    
    addsd %xmm5, %xmm4
    
    # Store y[i]
    movsd %xmm4, (%r10, %rax, 8)
    
    inc %r11
    jmp .outer
    
.done:
    ret
