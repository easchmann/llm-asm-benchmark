    .text
    .globl spmv
    .type spmv, @function
spmv:
    # System V AMD64 calling convention:
    # RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col, R8 = val, R9 = x
    # [RSP+8] = y
    
    mov 8(%rsp), %r10          # r10 = y
    test %rdi, %rdi            # if nrows == 0, return (but nrows >= 1 per spec)
    je .Lreturn
    
    xor %rax, %rax             # row index i = 0
    vxorpd %ymm0, %ymm0, %ymm0 # zero accumulator
    
.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx,%rax,8), %r11    # r11 = rowptr[i]
    mov 8(%rdx,%rax,8), %r12   # r12 = rowptr[i+1]
    cmp %r11, %r12             # compare rowptr[i+1] with rowptr[i]
    je .Lstore_zero            # if equal, row is empty
    
    # Inner loop: process nonzeros in this row
    vxorpd %ymm1, %ymm1, %ymm1 # clear accumulator for this row
    mov %r11, %r13             # r13 = k = rowptr[i]
    
.Linner_loop:
    # Process 2 elements at a time with AVX (ymm = 4 doubles, but col is long so we do 2)
    mov (%rcx,%r13,8), %r14    # r14 = col[k]
    mov 8(%rcx,%r13,8), %r15   # r15 = col[k+1]
    vmovsd (%r8,%r13,8), %xmm2 # xmm2 = val[k]
    vmovsd 8(%r8,%r13,8), %xmm3 # xmm3 = val[k+1]
    vmovsd (%r9,%r14,8), %xmm4 # xmm4 = x[col[k]]
    vmovsd (%r9,%r15,8), %xmm5 # xmm5 = x[col[k+1]]
    vmulsd %xmm4, %xmm2, %xmm2 # xmm2 = val[k] * x[col[k]]
    vmulsd %xmm5, %xmm3, %xmm3 # xmm3 = val[k+1] * x[col[k+1]]
    vaddsd %xmm2, %xmm1, %xmm1 # accumulate low
    vaddsd %xmm3, %xmm1, %xmm1 # accumulate high
    add $2, %r13               # k += 2
    cmp %r12, %r13
    jb .Linner_loop            # while k < rowptr[i+1]
    
    # Handle odd element if any
    cmp %r12, %r13
    je .Lstore_result
    mov (%rcx,%r13,8), %r14    # r14 = col[k]
    vmovsd (%r8,%r13,8), %xmm2 # xmm2 = val[k]
    vmovsd (%r9,%r14,8), %xmm4 # xmm4 = x[col[k]]
    vmulsd %xmm4, %xmm2, %xmm2 # xmm2 = val[k] * x[col[k]]
    vaddsd %xmm2, %xmm1, %xmm1 # accumulate
    
.Lstore_result:
    vmovsd %xmm1, (%r10,%rax,8) # y[i] = sum
    jmp .Lnext_row
    
.Lstore_zero:
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rax,8) # y[i] = 0
    
.Lnext_row:
    inc %rax                   # i++
    cmp %rdi, %rax
    jne .Louter_loop           # while i < nrows
    
.Lreturn:
    vzeroupper                 # clean up AVX state
    ret

.size spmv, .-spmv
