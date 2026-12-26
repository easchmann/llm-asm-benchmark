    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Result in %xmm0
    
    # Save callee-saved registers we use
    pushq   %r12
    pushq   %r13
    pushq   %rbx
    
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x
    
    # Pass 1: find max |x[i]|
    xorps   %xmm0, %xmm0        # max_val = 0.0
    xorq    %rbx, %rbx          # i = 0
    movq    %r12, %rax          # limit = n
    
    # Load sign mask once: 0x7FFFFFFFFFFFFFFF
    # Put it in a register to avoid repeated memory loads
    movabs  $0x7FFFFFFFFFFFFFFF, %r8
    movq    %r8, %xmm2          # xmm2 = sign mask (for AND)
    
.Lp1:
    movsd   (%r13,%rbx,8), %xmm1
    # Apply sign mask to get absolute value
    andps   %xmm2, %xmm1
    # Update max
    maxpd   %xmm0, %xmm1
    movaps  %xmm1, %xmm0
    incq    %rbx
    cmpq    %rax, %rbx
    jl      .Lp1
    
    # If max == 0, return 0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jz      .Lret0
    
    # Pass 2: sum += (x[i] / max)^2
    xorps   %xmm1, %xmm1        # sum = 0.0
    xorq    %rbx, %rbx          # i = 0
    movq    %r12, %rax          # limit = n
    
.Lp2:
    movsd   (%r13,%rbx,8), %xmm2
    # xmm2 = x[i] / max
    divsd   %xmm0, %xmm2
    # xmm2 = (x[i]/max)^2
    mulsd   %xmm2, %xmm2
    # sum += xmm2
    addsd   %xmm2, %xmm1
    incq    %rbx
    cmpq    %rax, %rbx
    jl      .Lp2
    
    # result = max * sqrt(sum)
    sqrtsd  %xmm1, %xmm1
    mulsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm0        # return in xmm0
    popq    %rbx
    popq    %r13
    popq    %r12
    ret
    
.Lret0:
    xorps   %xmm0, %xmm0
    popq    %rbx
    popq    %r13
    popq    %r12
    ret
    
    .size nrm2, .-nrm2
