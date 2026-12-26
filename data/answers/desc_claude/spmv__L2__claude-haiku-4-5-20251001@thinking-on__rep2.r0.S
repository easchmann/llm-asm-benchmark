.globl spmv
.text
spmv:
    push %rbp
    mov %rsp, %rbp
    
    # Load y pointer from stack (7th argument at rsp+16 after push rbp)
    mov 16(%rsp), %r10
    
    # Initialize row counter
    xor %r11, %r11
    
.loop_rows:
    # Check if i < nrows
    cmp %rdi, %r11
    jge .done
    
    # Get rowptr[i] and rowptr[i+1]
    mov (%rdx, %r11, 8), %r12
    mov 8(%rdx, %r11, 8), %r13
    
    # Initialize accumulator for y[i] to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty (rowptr[i] >= rowptr[i+1])
    cmp %r13, %r12
    jge .store_result
    
.loop_cols:
    # Load col[j]
    mov (%rcx, %r12, 8), %r14
    
    # Load val[j]
    movsd (%r8, %r12, 8), %xmm1
    
    # Load x[col[j]]
    movsd (%r9, %r14, 8), %xmm2
    
    # Accumulate: y[i] += val[j] * x[col[j]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    # Move to next non-zero in the row
    inc %r12
    
    # Check if j < rowptr[i+1]
    cmp %r13, %r12
    jl .loop_cols
    
.store_result:
    # Store y[i] = accumulated sum
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    inc %r11
    jmp .loop_rows
    
.done:
    pop %rbp
    ret
