.globl spmv
.section .text
spmv:
    push %r13
    push %r14
    
    # Get y pointer from the stack (offset increased by 16 due to 2 pushes)
    mov 24(%rsp), %r10    # r10 = y pointer
    
    # Initialize row index i = 0
    xor %r11, %r11        # r11 = i
    
.row_loop:
    # Check if i >= nrows
    cmp %rdi, %r11
    jge .done
    
    # Load rowptr[i]
    mov (%rdx, %r11, 8), %rax    # rax = k = rowptr[i]
    
    # Load rowptr[i+1]
    mov 8(%rdx, %r11, 8), %r13   # r13 = k_end = rowptr[i+1]
    
    # Initialize accumulator
    xorpd %xmm0, %xmm0           # sum = 0.0
    
    # Skip inner loop if row is empty
    cmp %r13, %rax
    jge .store_result
    
.nnz_loop:
    # Load col[k]
    mov (%rcx, %rax, 8), %r14    # r14 = col[k]
    
    # Load val[k]
    movsd (%r8, %rax, 8), %xmm1  # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd (%r9, %r14, 8), %xmm2  # xmm2 = x[col[k]]
    
    # Multiply
    mulsd %xmm2, %xmm1           # xmm1 = val[k] * x[col[k]]
    
    # Accumulate
    addsd %xmm1, %xmm0           # sum += val[k] * x[col[k]]
    
    # Next non-zero position
    inc %rax                      # k++
    
    cmp %r13, %rax
    jl .nnz_loop
    
.store_result:
    # Store y[i] = sum
    movsd %xmm0, (%r10, %r11, 8) # y[i] = sum
    
    # Next row
    inc %r11                      # i++
    
    jmp .row_loop
    
.done:
    pop %r14
    pop %r13
    ret
