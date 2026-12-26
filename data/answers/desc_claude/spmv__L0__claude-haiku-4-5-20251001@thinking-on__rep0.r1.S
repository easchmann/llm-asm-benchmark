.globl spmv
spmv:
    pushq %r12            # Preserve callee-saved r12
    
    movq 16(%rsp), %r10   # r10 = y pointer
    xorq %r11, %r11       # r11 = i = 0
    
.Louter:
    cmpq %rdi, %r11       # Compare i with nrows
    jge .Ldone            # If i >= nrows, done
    
    movq (%rdx,%r11,8), %rax      # rax = rowptr[i]
    movq 8(%rdx,%r11,8), %rsi     # rsi = rowptr[i+1]
    
    xorpd %xmm0, %xmm0            # xmm0 = 0.0 (sum)
    
.Linner:
    cmpq %rsi, %rax               # Compare k with rowptr[i+1]
    jge .Lstore_result            # If k >= end, exit inner loop
    
    movsd (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    movq (%rcx,%rax,8), %r12      # r12 = col[k]
    mulsd (%r9,%r12,8), %xmm1     # xmm1 *= x[col[k]]
    addsd %xmm1, %xmm0            # xmm0 += xmm1
    
    incq %rax                      # k++
    jmp .Linner
    
.Lstore_result:
    movsd %xmm0, (%r10,%r11,8)    # y[i] = xmm0
    
    incq %r11                      # i++
    jmp .Louter
    
.Ldone:
    popq %r12             # Restore r12
    ret
