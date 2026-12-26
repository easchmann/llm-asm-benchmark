    .text
    .globl nrm2
    .p2align 4
nrm2:
    # Arguments:
    #   %rdi = n
    #   %rsi = x (pointer)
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
    # haddpd %xmm0, %xmm1  =>  [sum0+sum1, sum1+sum0]
    # We only need the low double
    haddpd  %xmm0, %xmm1
    movsd   %xmm1, %xmm0

    # Compute square root
    sqrtsd  %xmm0, %xmm0

    ret
