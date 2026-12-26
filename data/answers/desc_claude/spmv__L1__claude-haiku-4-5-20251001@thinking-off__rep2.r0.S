# x86-64 assembly implementation of SpMV (Sparse Matrix-Vector multiplication)
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, 
#           const double *val, const double *x, double *y)
#
# Arguments (System V AMD64 ABI):
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# rsp+8 = y (on stack after return address)

.globl spmv
.type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Get y pointer from stack argument
    mov 16(%rbp), %r10      # r10 = y
    
    # r11 = nrows, r12 = rowptr, r13 = col, r14 = val, r15 = x
    mov %rdi, %r11          # r11 = nrows
    mov %rdx, %r12          # r12 = rowptr
    mov %rcx, %r13          # r13 = col
    mov %r8, %r14           # r14 = val
    mov %r9, %r15           # r15 = x
    
    # Check if nrows <= 0
    test %r11, %r11
    jle .Ldone
    
    # rbx will be the row counter
    xor %rbx, %rbx          # rbx = 0 (current row index)
    
.Lrow_loop:
    # Check if we've processed all rows
    cmp %rbx, %r11
    jle .Ldone
    
    # Get row start and end indices from rowptr
    mov (%r12,%rbx,8), %rax     # rax = rowptr[i]
    mov 8(%r12,%rbx,8), %rcx    # rcx = rowptr[i+1]
    
    # Initialize accumulator for y[i]
    xorpd %xmm0, %xmm0          # xmm0 = 0.0 (double)
    
    # Check if row is empty
    cmp %rax, %rcx
    jle .Lrow_empty
    
    # r8d will be the position counter within the row
    mov %rax, %r8               # r8 = rowptr[i]
    
.Lelement_loop:
    cmp %r8, %rcx
    jle .Lrow_sum_done
    
    # Get column index from col[k]
    mov (%r13,%r8,8), %rax      # rax = col[k]
    
    # Load val[k]
    movsd (%r14,%r8,8), %xmm1   # xmm1 = val[k]
    
    # Load x[col[k]]
    movsd (%r15,%rax,8), %xmm2  # xmm2 = x[col[k]]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1          # xmm1 = val[k] * x[col[k]]
    addsd %xmm1, %xmm0          # xmm0 += val[k] * x[col[k]]
    
    # Move to next element
    inc %r8
    jmp .Lelement_loop
    
.Lrow_sum_done:
    # Store y[i] = accumulated sum
    movsd %xmm0, (%r10,%rbx,8)  # y[i] = xmm0
    
.Lrow_empty:
    # Move to next row
    inc %rbx
    jmp .Lrow_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
