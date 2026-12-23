    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # Return sqrt(sum(x[i]^2)) in xmm0
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x
    movq    $0, %rax         # rax = i (loop counter)
    
    # Initialize s = 0.0 in xmm0
    vpxor   %xmm0, %xmm0, %xmm0
    
    testq   %r12, %r12
    jle     .Lend_loop
    
.Lloop:
    # Load x[i] = x[r13 + rax*8]
    movsd   (%r13, %rax, 8), %xmm1
    
    # Square: xmm1 = xmm1 * xmm1
    mulsd   %xmm1, %xmm1
    
    # Add: xmm0 += xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lloop
    
.Lend_loop:
    # xmm0 = s, need sqrt(s)
    # Use vsqrtsd
    vsqrtsd %xmm0, %xmm0, %xmm0
    
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
