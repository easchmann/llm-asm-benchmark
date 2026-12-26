.text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # 8(%rsp) = y

    movq  8(%rsp), %r10    # y
    movq  %rdi, %rax       # rax = nrows (loop counter)

    # We'll iterate over rows using r10 (y pointer) and rdx (rowptr pointer)
    # Actually, let's use a row index counter
    xorl  %ecx, %ecx       # row index i = 0... but wait, rcx is col pointer!
    
    # Let me re-plan registers:
    # rdi = nrows (also used as counter)
    # rsi = ncols (not really needed for the algorithm, but available)
    # rdx = rowptr
    # rcx = col
    # r8  = val
    # r9  = x
    # r10 = y
    # rax = row index / counter
    # r11 = col[k]
    # xmm0 = sum
    # xmm1 = temp

    # Use r12 as row index counter
    xorl  %r12d, %r12d     # row index i = 0

.Louter:
    # k_start = rowptr[i]
    movq  (%rdx,%r12,8), %r13   # r13 = rowptr[i] = k
    # k_end = rowptr[i+1]
    movq  8(%rdx,%r12,8), %r14  # r14 = rowptr[i+1] = end
    
    # Initialize sum to 0.0
    xorps %xmm0, %xmm0

    # Inner loop: for k = k_start to k_end-1
    #   sum += val[k] * x[col[k]]
    
.Linner:
    cmpq  %r14, %r13
    je    .Linner_done
    
    # col_idx = col[k]
    movq  (%rcx,%r13,8), %r11   # r11 = col[k]
    
    # val_k = val[k]
    movsd (%r8,%r13,8), %xmm1   # xmm1 = val[k]
    
    # x_val = x[col[k]]
    movsd (%r9,%r11,8), %xmm2   # xmm2 = x[col[k]]
    
    # sum += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1           # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0           # xmm0 += xmm1
    
    incq  %r13
    jmp   .Linner

.Linner_done:
    # y[i] = sum
    movsd %xmm0, (%r10,%r12,8)
    
    # Next row
    incq  %r12
    cmpq  %rdi, %r12
    jl    .Louter

    ret

.size spmv, .-spmv
