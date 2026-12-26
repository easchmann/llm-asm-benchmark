# spmv - Sparse Matrix-Vector multiplication (CSR format)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments (System V):
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y
#
# Uses: SSE2 scalar double arithmetic
#
.globl spmv
.type spmv, @function

spmv:
    # Save y pointer (7th arg) from stack
    movq    8(%rsp), r10        # y = *(double **) (stack + 8)
    
    # rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y
    
    # We'll iterate through rows
    # rdi = remaining rows
    # r12 = pointer to current rowptr entry (starts at rowptr, i.e., rdx)
    # r13 = pointer to current y entry (starts at y, i.e., r10)
    
    movq    rdx, r12            # r12 = rowptr pointer (current row i)
    movq    r10, r13            # r13 = y pointer (current row i)
    
    # Outer loop: for each row
    # rdi = nrows (remaining)
    
outer_loop:
    testq   rdi, rdi
    jle     .Ldone
    
    # k = rowptr[i]  -> *(long*)r12
    # end = rowptr[i+1] -> *(long*)(r12 + 8)
    movq    (r12), rax          # rax = rowptr[i] = k
    movq    8(r12), r14         # r14 = rowptr[i+1] = end
    
    # Initialize sum to 0.0
    xorpd   xmm0, xmm0
    
    # Inner loop: while k < end
    # rax = k, r14 = end
    # col[k] = col + 8*k  -> (rcx + 8*rax)
    # val[k] = val + 8*k  -> (r8 + 8*rax)
    # x[col[k]] = x + 8*col[k]
    
.Linner_loop:
    cmpq    rax, r14
    jge     .Linner_done
    
    # Load col[k]
    movq    (rcx, rax, 8), r11  # r11 = col[k]
    
    # Load val[k]
    movsd   (r8, rax, 8), xmm1  # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd   (r9, r11, 8), xmm2  # xmm2 = x[col[k]]
    
    # Multiply: xmm1 = val[k] * x[col[k]]
    mulsd   xmm1, xmm2
    
    # Add to sum
    addsd   xmm0, xmm1
    
    # k++
    incq    rax
    
    jmp     .Linner_loop

.Linner_done:
    # Store y[i] = sum
    movsd   xmm0, (r13)
    
    # Advance pointers
    addq    r12, 8              # next rowptr entry
    addq    r13, 8              # next y entry
    
    # Decrement row counter
    decq    rdi
    
    jmp     outer_loop

.Ldone:
    ret

.size spmv, .-spmv
