.section .text
.globl spmv
spmv:
    pushq %r12
    
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols (unused)
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 16(%rsp) = y (after pushing r12)
    
    movq 16(%rsp), %rax       # rax = y
    xorq %r10, %r10           # r10 = i = 0
    
.loop_i:
    cmpq %rdi, %r10           # if i >= nrows
    jge .done
    
    # Get rowptr[i] and rowptr[i+1]
    movq (%rdx, %r10, 8), %r11      # r11 = rowptr[i]
    movq 8(%rdx, %r10, 8), %r12     # r12 = rowptr[i+1]
    
    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmpq %r12, %r11
    jge .store_result
    
.loop_k:
    cmpq %r12, %r11           # if k >= rowptr[i+1]
    jge .store_result
    
    # Get col[k]
    movq (%rcx, %r11, 8), %rsi      # rsi = col[k]
    
    # Load val[k] and x[col[k]]
    movsd (%r8, %r11, 8), %xmm1     # xmm1 = val[k]
    movsd (%r9, %rsi, 8), %xmm2     # xmm2 = x[col[k]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1              # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    incq %r11
    jmp .loop_k
    
.store_result:
    # Store result in y[i]
    movsd %xmm0, (%rax, %r10, 8)
    
    incq %r10
    jmp .loop_i
    
.done:
    popq %r12
    ret
