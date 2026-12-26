	.text
	.globl dot
	.type dot, @function

dot:
    # Arguments (System V x86-64):
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    # Return in %xmm0

    # Save the original n to a caller-saved register
    mov    %rdi, %r8

    # Initialize accumulators
    xorpd  %xmm0, %xmm0
    xorpd  %xmm3, %xmm3

    # Check if n is odd
    testl  $1, %edi
    jle    .Ldo_scalar   # n <= 0, but n >= 1 per spec; handle n=1 as odd
    # Actually, let's just check odd/even properly:
    # If (n & 1) is set, we have a scalar remainder.

    # Compute vector count (n / 2)
    shr    $1, %rdi
    mov    %rdi, %rcx

    # If no pairs to process, skip to reduction
    test   %rcx, %rcx
    je     .Lreduce

.Lvec_body:
    # Process 2 doubles per iteration
    # %rcx = number of remaining pairs
    # %rsi, %rdx = pointers to current elements
    # %xmm3 = vector accumulator

    movupd (%rsi), %xmm1
    movupd (%rdx), %xmm2
    mulpd  %xmm2, %xmm1
    addpd  %xmm1, %xmm3
    addq   $16, %rsi
    addq   $16, %rdx
    decq   %rcx
    jnz    .Lvec_body

.Lreduce:
    # Reduce vector accumulator into scalar accumulator
    # %xmm3 contains [sum_low, sum_high]
    movhpd %xmm3, %xmm1      # %xmm1 = high part of %xmm3
    addsd  %xmm1, %xmm3      # %xmm3 low = sum_low + sum_high
    addsd  %xmm3, %xmm0      # %xmm0 += total vector sum

    # Check if there was an odd remainder
    testb  $1, %r8b
    je     .Lend

    # Process the last element if n was odd
    movsd  (%rsi), %xmm1
    movsd  (%rdx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

.Lend:
    ret

	.size dot, .-dot
