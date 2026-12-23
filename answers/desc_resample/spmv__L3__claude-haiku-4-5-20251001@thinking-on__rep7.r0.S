.text
.globl spmv

spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols (unused)
    # %rdx = rowptr
    # %rcx = col
    # %r8 = val
    # %r9 = x
    # 8(%rsp) = y (7th argument on stack)
    
    movq 8(%rsp), %rax          # %rax = y pointer
    testq %rdi, %rdi            # if nrows <= 0, skip
    jle .done
    xorq %r10, %r10             # %r10 = row index (0)

.row_loop:
    cmpq %rdi, %r10             # if row >= nrows, done
    jge .done
    
    # Load row start and end indices from rowptr
    movq (%rdx, %r10, 8), %r11  # %r11 = rowptr[row]
    movq 8(%rdx, %r10, 8), %r12 # %r12 = rowptr[row+1]
    
    xorpd %xmm0, %xmm0          # sum = 0.0
    
    # Check if row is empty
    cmpq %r12, %r11             # if rowptr[row] >= rowptr[row+1], skip nnz loop
    jge .store_result

.nnz_loop:
    # Load column index and perform multiplication-accumulation
    movq (%rcx, %r11, 8), %rsi  # %rsi = col[nnz_idx]
    
    movsd (%r8, %r11, 8), %xmm1 # %xmm1 = val[nnz_idx]
    movsd (%r9, %rsi, 8), %xmm2 # %xmm2 = x[col[nnz_idx]]
    
    mulsd %xmm2, %xmm1          # %xmm1 *= %xmm2
    addsd %xmm1, %xmm0          # sum += %xmm1
    
    incq %r11                   # nnz_idx++
    cmpq %r12, %r11             # if nnz_idx < rowptr[row+1], continue
    jl .nnz_loop

.store_result:
    movsd %xmm0, (%rax, %r10, 8) # y[row] = sum
    incq %r10                   # row++
    jmp .row_loop

.done:
    ret
