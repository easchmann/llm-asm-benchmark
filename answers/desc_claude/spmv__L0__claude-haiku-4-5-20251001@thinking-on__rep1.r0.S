.globl spmv
spmv:
    push %r12
    
    mov 16(%rsp), %rax      # rax = y
    xor %r10, %r10          # r10 = i
    
.loop_i:
    cmp %rdi, %r10          # if i >= nrows, break
    jge .done
    
    xorpd %xmm0, %xmm0      # s = 0.0
    
    mov (%rdx, %r10, 8), %r11       # r11 = rowptr[i]
    mov 8(%rdx, %r10, 8), %r12      # r12 = rowptr[i+1]
    
.loop_k:
    cmp %r12, %r11          # if k >= rowptr[i+1], break
    jge .loop_k_done
    
    mov (%rcx, %r11, 8), %rsi       # rsi = col[k]
    movsd (%r8, %r11, 8), %xmm1     # xmm1 = val[k]
    movsd (%r9, %rsi, 8), %xmm2     # xmm2 = x[col[k]]
    
    mulsd %xmm2, %xmm1             # xmm1 = xmm1 * xmm2
    addsd %xmm1, %xmm0             # xmm0 = xmm0 + xmm1
    
    inc %r11                # k++
    jmp .loop_k
    
.loop_k_done:
    movsd %xmm0, (%rax, %r10, 8)   # y[i] = s
    
    inc %r10                # i++
    jmp .loop_i
    
.done:
    pop %r12
    ret
