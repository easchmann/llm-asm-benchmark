    .text
    .globl spmv
spmv:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # rsp+8 = y (since return address is at rsp)
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # Load y into r10
    movq 8(%rsp), %r10  # Note: rsp has changed by 24 bytes now (3 pushes)

    # Compute nrows; loop over rows
    xorl %eax, %eax          # row index i
.Lrow_loop:
    cmpq %rax, %rdi
    jae .Lrow_check          # if i < nrows, continue
    jmp .Ldone

.Lrow_check:
    # Load rowptr[i] and rowptr[i+1]
    movq (%rdx,%rax,8), %r11    # start = rowptr[i]
    movq 8(%rdx,%rax,8), %r12   # end = rowptr[i+1]
    
    # Check if empty row
    cmpq %r12, %r11
    jge .Lempty_row            # if start >= end, skip accumulation

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0         # sum (double)

    # Loop over nonzeros in row
    movq %r11, %rbx            # k = start
.Lnz_loop:
    cmpq %r12, %rbx
    jge .Lrow_done             # if k >= end, done

    # Load col[k]
    movq (%rcx,%rbx,8), %r13   # j = col[k]
    # Load val[k]
    movsd (%r8,%rbx,8), %xmm1  # a = val[k]
    # Load x[j]
    movsd (%r9,%r13,8), %xmm2  # xj = x[j]
    # Multiply a * x[j]
    mulsd %xmm2, %xmm1
    # Add to sum
    addsd %xmm1, %xmm0

    incq %rbx
    jmp .Lnz_loop

.Lrow_done:
    # Store sum in y[i]
    movsd %xmm0, (%r10,%rax,8)
    jmp .Lnext_row

.Lempty_row:
    # Store 0.0 in y[i]
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax,8)

.Lnext_row:
    incq %rax
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    popq %rbx
    ret
