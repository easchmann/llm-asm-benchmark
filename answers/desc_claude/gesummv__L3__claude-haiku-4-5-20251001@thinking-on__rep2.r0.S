.globl gesummv
.text
gesummv:
    push %rbx
    push %r14
    push %r15
    
    mov %rdi, %rbx          # rbx = n
    
    xor %r14, %r14          # r14 = i = 0
    
.loop_i:
    cmp %rbx, %r14
    jge .done
    
    xorpd %xmm2, %xmm2      # sum_a = 0
    xorpd %xmm3, %xmm3      # sum_b = 0
    xor %r15, %r15          # r15 = j = 0
    
.loop_j:
    cmp %rbx, %r15
    jge .end_j
    
    movsd (%r8, %r15, 8), %xmm4  # xmm4 = x[j]
    
    mov %r14, %rax
    imul %rbx, %rax         # rax = i*n
    add %r15, %rax          # rax = i*n + j
    
    movsd (%rsi, %rax, 8), %xmm5  # xmm5 = A[i*n + j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2
    
    movsd (%rdx, %rax, 8), %xmm5   # xmm5 = B[i*n + j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r15
    jmp .loop_j
    
.end_j:
    mulsd %xmm0, %xmm2      # sum_a *= alpha
    mulsd %xmm1, %xmm3      # sum_b *= beta
    addsd %xmm3, %xmm2      # sum_a += sum_b
    movsd %xmm2, (%r9, %r14, 8)  # y[i] = result
    
    inc %r14
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %rbx
    ret
