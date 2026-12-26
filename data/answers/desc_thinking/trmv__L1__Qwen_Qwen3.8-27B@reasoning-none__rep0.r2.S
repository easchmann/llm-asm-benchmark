	.text
	.globl trmv
	.type trmv, @function

trmv:
    # Save arguments in callee-saved registers (or push/pop)
    # We'll push callee-saved registers we use and restore before return.
    # Actually, let's just push the ones we need to save.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64):
    #   %rdi = n
    #   %rsi = L
    #   %rdx = x
    #   %rcx = y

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

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size trmv, .-trmv
