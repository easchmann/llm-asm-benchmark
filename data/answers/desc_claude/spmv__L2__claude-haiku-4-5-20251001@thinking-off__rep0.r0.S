.globl spmv
.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
#           const double *val, const double *x, double *y)
#
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# rsp+8 = y

spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # y is at [rbp+16]
    mov 16(%rbp), %r10          # r10 = y
    
    # Handle the case where nrows == 0
    test %rdi, %rdi
    jz .done
    
    xor %r11, %r11              # r11 = row counter (0 to nrows-1)
    
.row_loop:
    cmp %r11, %rdi
    jle .done
    
    # Get row start and end indices
    mov (%rdx, %r11, 8), %r12   # r12 = rowptr[row]
    mov 8(%rdx, %r11, 8), %r13  # r13 = rowptr[row+1]
    
    # Initialize accumulator for this row
    pxor %xmm0, %xmm0           # xmm0 = 0.0 (double)
    
    # Check if row is empty
    cmp %r12, %r13
    jle .row_empty
    
    # Process nonzeros in this row
    mov %r12, %r14              # r14 = current index in col/val
    
.nnz_loop:
    cmp %r14, %r13
    jle .row_done
    
    # Get column index and value
    mov (%rcx, %r14, 8), %r15   # r15 = col[nnz_idx]
    movsd (%r8, %r14, 8), %xmm1 # xmm1 = val[nnz_idx]
    
    # Get x[col[nnz_idx]]
    movsd (%r9, %r15, 8), %xmm2 # xmm2 = x[col_idx]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1          # xmm1 = val * x[col]
    addsd %xmm1, %xmm0          # xmm0 += val * x[col]
    
    inc %r14
    jmp .nnz_loop
    
.row_done:
    # Store result in y[row]
    movsd %xmm0, (%r10, %r11, 8)
    inc %r11
    jmp .row_loop
    
.row_empty:
    # Store 0.0 in y[row]
    movsd %xmm0, (%r10, %r11, 8)
    inc %r11
    jmp .row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
