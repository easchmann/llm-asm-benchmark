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
    mov     r10, 8(%rsp)       # y = *(double **) (stack + 8)
    
    # Save rowptr, col, val, x pointers in callee-saved registers
    # Actually, let's use caller-saved since we're in a leaf function
    # rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x, r10 = y
    
    # We'll iterate through rows
    # rdi = remaining rows
    # r12 = pointer to current rowptr entry (starts at rowptr, i.e., rdx)
    # r13 = pointer to current y entry (starts at y, i.e., r10)
    
    mov     r12, rdx           # r12 = rowptr pointer (current row i)
    mov     r13, r10           # r13 = y pointer (current row i)
    
    # Outer loop: for each row
    # rdi = nrows (remaining)
    
outer_loop:
    test    rdi, rdi
    jle     .Ldone
    
    # k = rowptr[i]  -> *(long*)r12
    # end = rowptr[i+1] -> *(long*)(r12 + 8)
    mov     rax, (r12)         # rax = rowptr[i] = k
    mov     rsi, 8(r12)        # rsi = rowptr[i+1] = end
    # rsi is used as end pointer, but we need it for something else? 
    # Let's use r14 for end
    mov     r14, 8(r12)        # r14 = rowptr[i+1] = end
    
    # Initialize sum to 0.0
    xorpd   xmm0, xmm0
    
    # Inner loop: while k < end
    # rax = k, r14 = end
    # col[k] = col + 8*k  -> (rcx + 8*rax)
    # val[k] = val + 8*k  -> (r8 + 8*rax)
    # x[col[k]] = x + 8*col[k]
    
.Linner_loop:
    cmp     rax, r14
    jge     .Linner_done
    
    # Load col[k]
    mov     r11, (rcx, rax, 8)  # r11 = col[k]
    
    # Load val[k]
    movsd   xmm1, (r8, rax, 8)  # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd   xmm2, (r9, r11, 8)  # xmm2 = x[col[k]]
    
    # Multiply: xmm1 = val[k] * x[col[k]]
    mulsd   xmm1, xmm2
    
    # Add to sum
    addsd   xmm0, xmm1
    
    # k++
    inc     rax
    
    jmp     .Linner_loop

.Linner_done:
    # Store y[i] = sum
    movsd   (r13), xmm0
    
    # Advance pointers
    add     r12, 8               # next rowptr entry
    add     r13, 8               # next y entry
    
    # Decrement row counter
    dec     rdi
    
    jmp     outer_loop

.Ldone:
    ret

.size spmv, .-spmv
