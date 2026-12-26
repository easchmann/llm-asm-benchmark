    .text
    .globl trmv
    .type trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Set up registers
    movq %rdi, %rax        # rax = n
    movq %rsi, %r8         # r8 = L pointer
    movq %rdx, %r9         # r9 = x pointer
    movq %rcx, %r10        # r10 = y pointer

    # n is at least 1
    testq %rax, %rax
    jz .Ldone             # safety check, should not happen

    # Initialize y to zero first
    xorps %xmm0, %xmm0
    movq %rax, %r11
    xorq %rbx, %rbx
.Lzero_y:
    movsd %xmm0, (%r10,%rbx,8)
    incq %rbx
    cmpq %r11, %rbx
    jl .Lzero_y

    # Outer loop over rows i = 0..n-1
    xorq %r12, %r12         # r12 = i (row index)
.Lrow_loop:
    # Compute dot product for row i: sum_{j=0..i} L[i][j] * x[j]
    xorps %xmm1, %xmm1      # accumulate result in xmm1
    
    # row pointer = L + i*n*8
    movq %r12, %r13
    imulq %rax, %r13        # r13 = i * n
    leaq (%r8,%r13,8), %r14 # r14 = L + i*n*8 (row i base)

    # Inner loop for j = 0..i
    xorq %rbx, %rbx         # rbx = j
    movq %r12, %rbp         # rbp = i (loop bound)

.Linner_loop:
    # Load L[i][j] and x[j]
    movsd (%r14,%rbx,8), %xmm2   # L[i][j]
    movsd (%r9,%rbx,8), %xmm3    # x[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    incq %rbx
    cmpq %rbp, %rbx
    jle .Linner_loop

    # Store result
    movsd %xmm1, (%r10,%r12,8)
    
    incq %r12
    cmpq %rax, %r12
    jl .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size trmv, .-trmv
