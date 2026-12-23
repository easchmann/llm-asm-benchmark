.text
.globl spmv
.align 16
spmv:
    # Load y pointer from stack before saving registers
    mov 8(%rsp), %r10
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Initialize row counter to 0
    xor %r11, %r11
    
.loop_rows:
    # Check if i >= nrows
    cmp %rdi, %r11
    jge .done
    
    # s = 0.0
    xorpd %xmm0, %xmm0
    
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %r12  # k_start = rowptr[i]
    mov 8(%rdx, %r11, 8), %r13  # k_end = rowptr[i+1]
    
    # Initialize k to k_start
    mov %r12, %r14
    
.loop_k:
    # Check if k >= k_end
    cmp %r13, %r14
    jge .end_k
    
    # Load col[k]
    mov (%rcx, %r14, 8), %r15
    
    # Load val[k]
    movsd (%r8, %r14, 8), %xmm1
    
    # Load x[col[k]]
    movsd (%r9, %r15, 8), %xmm2
    
    # Compute val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    
    # Add to sum
    addsd %xmm1, %xmm0
    
    # Increment k
    inc %r14
    jmp .loop_k
    
.end_k:
    # Store result in y[i]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Increment i
    inc %r11
    jmp .loop_rows
    
.done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
