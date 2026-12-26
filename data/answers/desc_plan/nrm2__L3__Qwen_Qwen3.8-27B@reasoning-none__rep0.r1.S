    .text
    .globl nrm2
    .p2align 4
nrm2:
    # Arguments:
    #   %rdi = n
    #   %rsi = x (pointer to first element)
    # Return value in %xmm0

    # Initialize accumulator to zero
    pxor    %xmm0, %xmm0

    # Check if n >= 2 for the vectorized loop
    cmp     $2, %rdi
    jl      .Lremainder

.Lvector_loop:
    # Load two doubles
    movupd  (%rsi), %xmm1
    # Square them
    mulpd   %xmm1, %xmm1
    # Add to accumulator
    addpd   %xmm1, %xmm0
    # Advance pointer and decrement count
    addq    $16, %rsi
    subq    $2, %rdi
    cmp     $2, %rdi
    jge     .Lvector_loop

.Lremainder:
    # Handle remaining element (n is 0 or 1 here)
    test    %rdi, %rdi
    je      .Lreduce

    # n == 1: process one double
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

.Lreduce:
    # Reduce %xmm0 (containing [sum0, sum1]) to a single scalar
    # We need sum0 + sum1
    # Use shuffle to duplicate the lower element, then add
    # movlhps %xmm0, %xmm1  # xmm1 = [sum0, sum0]
    # addpd %xmm0, %xmm1    # xmm1 = [sum0+sum0, sum1+sum0] -- wait, this is wrong.
    
    # Correct reduction:
    # We want sum0 + sum1.
    # movlhps %xmm0, %xmm1  # xmm1 = [sum0, sum0]
    # shufpd $1, %xmm1, %xmm2  # xmm2 = [sum1, sum1]
    # addpd %xmm1, %xmm2   # xmm2 = [sum0+sum1, sum1+sum0]
    
    # Simpler:
    # haddpd %xmm0, %xmm1  # xmm1 = [sum0+sum1, sum1+sum0]
    # This is actually correct and simpler.
    haddpd  %xmm0, %xmm1
    
    # Take the low double
    movsd   %xmm1, %xmm0

    # Compute square root
    sqrtsd  %xmm0, %xmm0

    ret
