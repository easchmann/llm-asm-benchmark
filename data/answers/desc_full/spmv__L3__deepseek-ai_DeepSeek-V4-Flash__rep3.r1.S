.globl spmv
.text

spmv:
    # System V calling convention:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, (stack) = y
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq 16(%rbp), %r10               # y pointer from stack
    
    xorl %r11d, %r11d                 # row = 0
    
row_loop:
    cmpq %rdi, %r11
    jge done
    
    movq (%rdx,%r11,8), %r12          # rowptr[row]
    leaq 1(%r11), %r13
    movq (%rdx,%r13,8), %r13          # rowptr[row+1]
    
    # Initialize sum to 0
    vxorpd %xmm0, %xmm0, %xmm0        # scalar 0.0
    
    movq %r12, %r14                   # k = rowptr[row]
    
    # Process row elements
    cmpq %r13, %r14
    jge row_done                       # empty row
    
scalar_loop:
    cmpq %r13, %r14
    jge row_done
    
    # Load col[k] and val[k]
    movq (%rcx,%r14,8), %rbx          # col index
    movq (%r8,%r14,8), %rax           # val bits
    
    # Load x[col[k]]
    movsd (%r9,%rbx,8), %xmm1         # x[col]
    vmovq %rax, %xmm2                 # val
    
    # sum += val * x[col]
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    
    incq %r14
    jmp scalar_loop
    
row_done:
    movsd %xmm0, (%r10,%r11,8)        # y[row] = sum
    incq %r11
    jmp row_loop
    
done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
