    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save registers that need to be preserved
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Initialize loop counters
    xorl %r8d, %r8d          # i = 0 (row index)
    
    # Outer loop over rows
.Lrow_loop:
    cmpq %rdi, %r8           # if i >= n, done
    jge .Ldone
    
    # Zero accumulator for y[i]
    xorpd %xmm0, %xmm0       # acc = 0.0
    
    # Inner loop over columns j = 0..i
    xorl %r9d, %r9d          # j = 0
    
    # Compute pointer to row i of L
    movq %r8, %rax
    imulq %rdi, %rax         # i * n
    leaq (%rsi,%rax,8), %r10 # L_row = L + i*n*8 (pointer to row i)
    
    leaq (%rdx,%r9,8), %r11  # x_ptr = x + j*8
    
.Linner_loop:
    cmpq %r8, %r9            # if j > i, exit inner loop
    jg .Lend_inner
    
    movsd (%r10,%r9,8), %xmm1   # L[i][j]
    mulsd (%r11), %xmm1         # L[i][j] * x[j]
    addsd %xmm1, %xmm0          # acc += L[i][j] * x[j]
    
    incq %r9                    # j++
    addq $8, %r11               # x_ptr++
    jmp .Linner_loop
    
.Lend_inner:
    # Store result to y[i]
    movsd %xmm0, (%rcx,%r8,8)
    
    incq %r8                    # i++
    jmp .Lrow_loop
    
.Ldone:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
    .size trmv, .-trmv
