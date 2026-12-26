.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = x (pointer to double array)
    #
    # Return value in xmm0 (double)

    test rdi, rdi
    jle .return_zero

    xorpd xmm0, xmm0        # sum of squares accumulator
    xor rax, rax            # loop counter
    
    # Process 2 doubles at a time with SSE2
    mov rcx, rdi
    shr rcx, 1              # rcx = n / 2 (pairs of doubles)
    
    test rcx, rcx
    jz .process_remainder
    
.loop_pairs:
    movupd xmm1, [rsi + rax*8]  # load two doubles
    mulpd xmm1, xmm1           # square them
    addpd xmm0, xmm1           # add to sum
    
    add rax, 2
    cmp rax, rcx
    jl .loop_pairs
    
.process_remainder:
    # Check if there's one more element (n is odd)
    test rdi, 1
    jz .horizontal_sum
    
    # Process last element
    mov rcx, rdi
    dec rcx
    movsd xmm1, [rsi + rcx*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    
.horizontal_sum:
    # xmm0 contains sum of squares (in lower 64 bits, upper may have data)
    # Extract lower double and compute sqrt
    sqrtsd xmm0, xmm0
    ret
    
.return_zero:
    xorpd xmm0, xmm0
    ret
