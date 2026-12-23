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
    pushq   %r15
    
    # Setup:
    #   %r14 = n
    #   %r12 = L
    #   %r13 = x
    #   %r15 = y
    
    movq    %rcx, %r15    # y
    movq    %rdx, %r13    # x
    movq    %rsi, %r12    # L
    movq    %rdi, %r14    # n
    
    # If n == 0, just return
    testq   %r14, %r14
    je      .Ldone
    
    # We'll iterate i from 0 to n-1.
    # For each i, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # We'll use a simple loop. Let's use scalar FMA/SSE for clarity,
    # but we can use SSE2 for loading doubles.
    
    # Let's use a loop counter i in %rbx
    xorq    %rbx, %rbx    # i = 0
    
.Louter_loop:
    # i is in %rbx
    # Check if i >= n
    cmpq    %rbx, %r14
    jge     .Ldone
    
    # Compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    
    # We'll iterate j from 0 to i
    # Use %r12 as base for L row: L + i*n
    # But we need to be careful with index computation.
    
    # Let's set up:
    #   L row pointer: L + i*n
    #   x pointer: x
    #   y[i] pointer: y + i
    
    # Compute L + i*n
    # i*n where i and n are longs (64-bit), so multiply
    movq    %rbx, %rax
    imulq   %r14, %rax    # rax = i * n
    lea     (%r12,%rax,8), %rax   # rax = L + i*n*8 = L + i*n (in bytes)
    
    # x + j: start at x
    movq    %r13, %rdx    # rdx = x pointer (temp)
    
    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0  # sum = 0.0
    
    # Inner loop: j from 0 to i
    # j in %rcx (but we saved rcx, so use another register)
    # Actually, let's use %r8 or something. Let's use a local register.
    # I'll use %r10 for j, but r10 is caller-saved. That's fine, we don't need to preserve it.
    # Actually, let's just use a loop with a counter.
    
    movq    %rbx, %r8     # r8 = i (upper bound for j, inclusive)
    xorq    %r9, %r9      # r9 = j = 0
    
.Linner_loop:
    # Check if j > i
    cmpq    %r8, %r9
    jg      .Linner_done
    
    # Load L[i*n + j]
    # Current L row pointer is in %rax
    # L[i*n + j] is at rax + j*8
    movq    %r9, %r10
    salq    $3, %r10      # r10 = j * 8
    movsd   (%rax,%r10), %xmm1   # xmm1 = L[i*n + j]
    
    # Load x[j]
    # x pointer is in %rdx
    # x[j] is at rdx + j*8
    # j*8 is already in r10
    movsd   (%rdx,%r10), %xmm2   # xmm2 = x[j]
    
    # sum += L[i*n+j] * x[j]
    # Use FMA if available, otherwise mulsd + addsd
    # Let's use mulsd + addsd for portability (SSE2)
    mulsd   %xmm1, %xmm2  # xmm2 = x[j] * L[i*n+j]
    addsd   %xmm2, %xmm0  # xmm0 += ...
    
    # j++
    incq    %r9
    jmp     .Linner_loop
    
.Linner_done:
    # Store y[i] = sum
    # y[i] is at r15 + i*8
    movq    %rbx, %r10
    salq    $3, %r10      # r10 = i * 8
    movsd   %xmm0, (%r15,%r10)
    
    # i++
    incq    %rbx
    jmp     .Louter_loop
    
.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
