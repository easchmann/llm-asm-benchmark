    .text
    .globl spmv
    .type spmv, @function
spmv:
    # System V AMD64 calling convention:
    # RDI = nrows, RSI = ncols, RDX = rowptr, RCX = col, R8 = val, R9 = x
    # [RSP+8] = y
    
    push %rbx                  # save callee-saved registers we will use
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 48(%rsp), %r10         # r10 = y (6 pushes * 8 = 48, plus return address 8 = 56, y at 56(%rsp) -> 48(%rsp) after 6 pushes? No.
                                 # At entry: [rsp] = ret, [rsp+8] = y.
                                 # After 6 pushes: rsp decreased by 48.
                                 # y is at old rsp+8 = new rsp+48+8 = new rsp+56.
                                 # So offset is 56(%rsp).
    
    test %rdi, %rdi            # if nrows == 0, return (but nrows >= 1 per spec)
    je .Lreturn
    
    xor %rax, %rax             # row index i = 0
    
.Louter_loop:
    # Load rowptr[i] and rowptr[i+1]
    mov (%rdx,%rax,8), %r11    # r11 = rowptr[i]
    mov 8(%rdx,%rax,8), %r12   # r12 = rowptr[i+1]
    cmp %r11, %r12             # compare rowptr[i+1] with rowptr[i]
    je .Lstore_zero            # if equal, row is empty
    
    # Inner loop: process nonzeros in this row
    vxorpd %xmm1, %xmm1, %xmm1 # clear accumulator for this row
    mov %r11, %r13             # r13 = k = rowptr[i]
    
.Linner_loop:
    # Check if at least 2 elements remain
    lea 1(%r13), %r14
    cmp %r12, %r14
    jb .Lprocess_two           # if k+1 < rowptr[i+1], process two
    
    # Process single element
    mov (%rcx,%r13,8), %r14    # r14 = col[k]
    vmovsd (%r8,%r13,8), %xmm2 # xmm2 = val[k]
    vmovsd (%r9,%r14,8), %xmm3 # xmm3 = x[col[k]]
    vmulsd %xmm3, %xmm2, %xmm2 # xmm2 = val[k] * x[col[k]]
    vaddsd %xmm2, %xmm1, %xmm1 # accumulate
    add $1, %r13               # k += 1
    jmp .Lcheck_inner_loop
    
.Lprocess_two:
    # Process 2 elements at a time
    mov (%rcx,%r13,8), %r14    # r14 = col[k]
    mov 8(%rcx,%r13,8), %r15   # r15 = col[k+1]
    vmovsd (%r8,%r13,8), %xmm2 # xmm2 = val[k]
    vmovsd 8(%r8,%r13,8), %xmm3 # xmm3 = val[k+1]
    vmovsd (%r9,%r14,8), %xmm4 # xmm4 = x[col[k]]
    vmovsd (%r9,%r15,8), %xmm5 # xmm5 = x[col[k+1]]
    vmulsd %xmm4, %xmm2, %xmm2 # xmm2 = val[k] * x[col[k]]
    vmulsd %xmm5, %xmm3, %xmm3 # xmm3 = val[k+1] * x[col[k+1]]
    vaddsd %xmm2, %xmm1, %xmm1 # accumulate
    vaddsd %xmm3, %xmm1, %xmm1 # accumulate
    add $2, %r13               # k += 2
    
.Lcheck_inner_loop:
    cmp %r12, %r13
    jb .Linner_loop            # while k < rowptr[i+1]
    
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
    pop %r15                   # restore callee-saved registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spmv, .-spmv
