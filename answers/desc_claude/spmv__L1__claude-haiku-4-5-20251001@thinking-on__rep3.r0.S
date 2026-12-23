.globl spmv
.section .text
spmv:
    # Load y pointer from [rsp+8] (7th argument)
    mov 8(%rsp), %rax
    # Initialize row index i = 0
    xor %r10, %r10
    # Load rowptr[0]
    mov (%rdx), %r11
    
.row_loop:
    # Check if i >= nrows
    cmp %rdi, %r10
    jge .done
    
    # Load rowptr[i+1]
    mov 8(%rdx, %r10, 8), %r13
    # Initialize accumulator sum = 0.0
    xorpd %xmm0, %xmm0
    # Skip inner loop if row is empty
    cmp %r13, %r11
    jge .store_result
    
.nnz_loop:
    # Load col[k] (column index)
    mov (%rcx, %r11, 8), %r14
    # Load val[k]
    movsd (%r8, %r11, 8), %xmm1
    # Load x[col[k]]
    movsd (%r9, %r14, 8), %xmm2
    # Multiply: val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    # Accumulate: sum += val[k] * x[col[k]]
    addsd %xmm1, %xmm0
    # Next non-zero position
    inc %r11
    cmp %r13, %r11
    jl .nnz_loop
    
.store_result:
    # Store y[i] = sum
    movsd %xmm0, (%rax, %r10, 8)
    # Next row
    inc %r10
    jmp .row_loop
    
.done:
    ret
