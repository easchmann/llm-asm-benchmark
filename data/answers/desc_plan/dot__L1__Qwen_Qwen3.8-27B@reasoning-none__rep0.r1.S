	.text
	.globl dot
	.type dot, @function

dot:
    # Arguments (System V x86-64):
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Return in %xmm0

    # Initialize accumulators
    xorpd  %xmm0, %xmm0
    xorpd  %xmm3, %xmm3

    # Check if n is odd and save the result
    testb  $1, %rdi
    setcc  %al

    # Compute vector count (n/2)
    shr    $1, %rdi
    mov    %rdi, %rcx

    # If no pairs to process, skip to reduction
    test   %rcx, %rcx
    je     .Lreduce

.Lvec_loop:
    # Process 2 doubles per iteration
    # %rcx = number of remaining pairs
    # %rsi, %rdx = pointers to current elements
    # %xmm3 = vector accumulator

.Lvec_body:
    movupd (%rsi), %xmm1
    movupd (%rdx), %xmm2
    pmulsd %xmm2, %xmm1
    addpd  %xmm1, %xmm3
    addq   $16, %rsi
    addq   $16, %rdx
    dec    %rcx
    jnz    .Lvec_body

.Lreduce:
    # Reduce vector accumulator into scalar accumulator
    # %xmm3 contains [sum_low, sum_high]
    movhpd %xmm3, %xmm1      # %xmm1 = high part of %xmm3
    addsd  %xmm1, %xmm3      # %xmm3 low = sum_low + sum_high
    addsd  %xmm3, %xmm0      # %xmm0 += total vector sum

    # Check if there was an odd remainder
    testb  %al, %al
    je     .Lend

    # Process the last element if n was odd
    movsd  (%rsi), %xmm1
    movsd  (%rdx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

.Lend:
    ret

	.size dot, .-dot
