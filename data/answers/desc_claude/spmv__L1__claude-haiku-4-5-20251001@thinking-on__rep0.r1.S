.globl spmv
.text
spmv:
    # Save y pointer (7th argument) before modifying stack
    movq 8(%rsp), %r10
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    
    # Initialize row counter
    xorq %r11, %r11
    
.loop_rows:
    # Check if we've processed all rows
    cmpq %rdi, %r11
    jge .done
    
    # Get start and end of nonzeros for current row
    movq (%rdx, %r11, 8), %rax       # rax = rowptr[r11]
    movq 8(%rdx, %r11, 8), %rbx      # rbx = rowptr[r11+1]
    
    # Initialize accumulator for y[r11]
    pxor %xmm0, %xmm0
    
.loop_nz:
    # Check if we've processed all nonzeros in this row
    cmpq %rbx, %rax
    jge .end_row
    
    # Load column index
    movq (%rcx, %rax, 8), %r12       # r12 = col[rax]
    
    # Load val[rax] and x[col[rax]]
    movsd (%r8, %rax, 8), %xmm1      # xmm1 = val[rax]
    movsd (%r9, %r12, 8), %xmm2      # xmm2 = x[col[rax]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1               # xmm1 = val[rax] * x[col[rax]]
    addsd %xmm1, %xmm0               # xmm0 += xmm1
    
    # Move to next nonzero
    incq %rax
    jmp .loop_nz
    
.end_row:
    # Store result y[r11]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Move to next row
    incq %r11
    jmp .loop_rows
    
.done:
    # Restore callee-saved registers
    popq %r12
    popq %rbx
    ret
