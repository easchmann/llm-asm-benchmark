	.text
	.globl trmv
	.type trmv, @function

trmv:
    # Arguments (System V AMD64):
    #   %rdi = n
    #   %rsi = L
    #   %rdx = x
    #   %rcx = y

    # Save arguments in callee-saved or scratch registers
    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # L base
    movq    %rdx, %r14      # x base
    movq    %rcx, %r15      # y base

    # Loop over rows i from 0 to n-1
    xorq    %r8, %r8        # i = 0

.row_loop:
    # For row i, compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    
    # Compute row start: L + i * n
    # %r8 = i, %r12 = n
    movq    %r8, %rax
    mulq    %r12            # %rax = i * n (low 64 bits)
    # %rdx has high 64 bits, but for reasonable n, it's 0
    
    # Row pointer in L
    leaq    (%r13, %rax, 8), %rax   # %rax = L + i*n (pointer to start of row i)

    # Accumulator
    xorpd   %xmm0, %xmm0    # acc = 0.0

    # Inner loop: j from 0 to i
    xorq    %r9, %r9        # j = 0

.inner_loop:
    # Load L[i][j] = *(%rax + j*8)
    movsd   (%rax, %r9, 8), %xmm1
    
    # Load x[j] = *(%r14 + j*8)
    movsd   (%r14, %r9, 8), %xmm2
    
    # Multiply
    mulsd   %xmm2, %xmm1    # xmm1 = L[i][j] * x[j]
    
    # Add to accumulator
    addsd   %xmm1, %xmm0    # acc += xmm1
    
    # Increment j
    incq    %r9
    
    # Check if j <= i
    cmpq    %r8, %r9
    jle     .inner_loop

    # Store y[i]
    movsd   %xmm0, (%r15, %r8, 8)
    
    # Increment i
    incq    %r8
    
    # Check if i < n
    cmpq    %r12, %r8
    jl      .row_loop

    ret

.size trmv, .-trmv
