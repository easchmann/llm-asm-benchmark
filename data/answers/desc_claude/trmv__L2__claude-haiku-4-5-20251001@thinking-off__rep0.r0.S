# x86-64 assembly implementation of trmv
# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

.globl trmv
.type trmv, @function
trmv:
    # rdi = n
    # rsi = L (lower triangular matrix, row-major)
    # rdx = x (input vector)
    # rcx = y (output vector)
    
    # Handle edge case
    cmp $0, %rdi
    jle .L_end
    
    # We'll compute y = L * x
    # For each row i from 0 to n-1:
    #   y[i] = sum(L[i,j] * x[j]) for j = 0 to i
    
    xor %r8, %r8            # i = 0 (current row)
    
.L_row_loop:
    cmp %r8, %rdi           # if i >= n, done
    jle .L_end
    
    # Compute y[i] = sum of L[i,j] * x[j] for j = 0..i
    xorpd %xmm0, %xmm0     # accumulator = 0.0
    xor %r9, %r9            # j = 0 (current column)
    
.L_col_loop:
    cmp %r9, %r8            # if j > i, done with this row
    jl .L_col_loop_end
    
    # Load L[i,j] = L[i*n + j]
    mov %r8, %r10
    imul %rdi, %r10         # r10 = i*n
    add %r9, %r10           # r10 = i*n + j
    movsd (%rsi,%r10,8), %xmm1  # xmm1 = L[i,j]
    
    # Load x[j]
    movsd (%rdx,%r9,8), %xmm2   # xmm2 = x[j]
    
    # Multiply and add
    mulsd %xmm2, %xmm1      # xmm1 = L[i,j] * x[j]
    addsd %xmm1, %xmm0      # accumulator += L[i,j] * x[j]
    
    inc %r9                  # j++
    jmp .L_col_loop
    
.L_col_loop_end:
    # Store y[i] = accumulator
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8                  # i++
    jmp .L_row_loop
    
.L_end:
    ret
