    .file "trmv.S"
    .globl trmv
    .type trmv, @function

trmv:
    # System V x86-64 ABI:
    #   rdi = n (long)
    #   rsi = L (const double*)
    #   rdx = x (const double*)
    #   rcx = y (double*)
    
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    
    # Setup:
    #   %r14 = n
    #   %r12 = L
    #   %r13 = x
    #   %rbx = y
    
    movq    %rcx, %rbx    # y
    movq    %rdx, %r13    # x
    movq    %rsi, %r12    # L
    movq    %rdi, %r14    # n
    
    # If n == 0, just return
    testq   %r14, %r14
    je      .Ldone
    
    # We'll iterate i from 0 to n-1.
    # For each i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # Let's use a loop counter i in %rax
    xorq    %rax, %rax    # i = 0
    
.Louter_loop:
    # i is in %rax
    # Check if i >= n
    cmpq    %rax, %r14
    jge     .Ldone
    
    # Compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # Compute L + i*n (byte offset)
    movq    %rax, %rcx
    imulq   %r14, %rcx    # rcx = i * n
    lea     (%r12,%rcx,8), %r8   # r8 = L + i*n*8 = pointer to row i
    
    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0  # sum = 0.0
    
    # Inner loop: j from 0 to i
    # j in %r10
    xorq    %r10, %r10    # j = 0
    movq    %rax, %r11    # r11 = i (upper bound for j, inclusive)
    
.Linner_loop:
    # Check if j > i
    cmpq    %r11, %r10
    jg      .Linner_done
    
    # Load L[i*n + j]
    # r8 + j*8
    movq    %r10, %r12
    salq    $3, %r12      # r12 = j * 8
    movsd   (%r8,%r12), %xmm1   # xmm1 = L[i*n + j]
    
    # Load x[j]
    # r13 + j*8
    movsd   (%r13,%r12), %xmm2  # xmm2 = x[j]
    
    # sum += L[i*n+j] * x[j]
    mulsd   %xmm1, %xmm2  # xmm2 = x[j] * L[i*n+j]
    addsd   %xmm2, %xmm0  # xmm0 += ...
    
    # j++
    incq    %r10
    jmp     .Linner_loop
    
.Linner_done:
    # Store y[i] = sum
    # y[i] is at rbx + i*8
    movq    %rax, %r12
    salq    $3, %r12      # r12 = i * 8
    movsd   %xmm0, (%rbx,%r12)
    
    # i++
    incq    %rax
    jmp     .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
