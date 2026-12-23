.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    #
    # Return value in xmm0 (double)

    testq %rdi, %rdi
    jle .return_zero

    xorpd %xmm0, %xmm0        # sum of squares accumulator
    xorq %rax, %rax           # loop counter
    
    # Process 2 doubles at a time with SSE2
    movq %rdi, %rcx
    shrq $1, %rcx             # rcx = n / 2 (pairs of doubles)
    
    testq %rcx, %rcx
    jz .process_remainder
    
.loop_pairs:
    movupd (%rsi, %rax, 8), %xmm1  # load two doubles
    mulpd %xmm1, %xmm1             # square them
    addpd %xmm1, %xmm0             # add to sum
    
    addq $2, %rax
    cmpq %rcx, %rax
    jl .loop_pairs
    
.process_remainder:
    # Check if there's one more element (n is odd)
    testq $1, %rdi
    jz .horizontal_sum
    
    # Process last element
    movq %rdi, %rcx
    decq %rcx
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
.horizontal_sum:
    # xmm0 contains sum of squares in both elements (if n is even)
    # or sum in lower element with 0 in upper (if n is odd or after remainder)
    # Perform horizontal sum: add upper and lower elements
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1      # xmm1[0] = xmm0[1]
    addsd %xmm1, %xmm0         # xmm0[0] += xmm1[0]
    
    # xmm0 contains total sum of squares
    # Compute sqrt
    sqrtsd %xmm0, %xmm0
    ret
    
.return_zero:
    xorpd %xmm0, %xmm0
    ret
