# x86-64 Linux, System V ABI
# double dot(long n, const double *x, const double *y)

    .text
    .globl dot
    .type dot, @function

dot:
    # Args: %rdi = n, %rsi = x, %rdx = y
    # Return: %xmm0

    testq %rdi, %rdi
    jle .Ldone

    # We'll use SSE2 for 2 doubles at a time (xmm)
    # Unroll by 2 to process 2 doubles per iteration when possible.

    # Handle odd count first: if n is odd, process one element and decrement n by 1
    testq $1, %rdi
    jne .Lodd_start

.Lmain_loop:
    # n >= 2 and even (or we've handled the odd)
    # Actually let's just do a simple loop processing 2 at a time
    # Check if n >= 2
    cmpq $2, %rdi
    jb .Lend_check

    # Load x[0], x[1] into xmm0, x[2], x[3] into xmm1? 
    # Actually, let's load pairs and multiply.
    
    # We can use _mm_madd_pd or just multiply and add.
    # Let's do: load two pairs, multiply, add to accumulator.
    
    # Accumulator in xmm2 (or we can keep in xmm0)
    # Let's use xmm0 as accumulator.
    
    # Load x[i], x[i+1]
    movapd (%rsi), %xmm1
    # Load y[i], y[i+1]
    movapd (%rdx), %xmm2
    # Multiply element-wise
    mulpd %xmm2, %xmm1
    # Add to accumulator
    addpd %xmm1, %xmm0
    
    # Advance pointers and counter
    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rdi
    
    # Check if we still have at least 2 elements
    cmpq $2, %rdi
    jae .Lmain_loop

.Lend_check:
    # Check if there's one more element (odd case that wasn't handled)
    testq %rdi, %rdi
    je .Ldone

.Lodd_end:
    # Handle one remaining element
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Ldone:
    ret

.Lodd_start:
    # n is odd: process one element first, then n-1 is even
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    # Initialize accumulator? No, we haven't initialized xmm0 yet.
    # Wait, we need to initialize accumulator to 0.
    # Let me restructure.

# Let me redo this more carefully.

# The issue: we need to initialize the accumulator to 0.0.

# Let me rewrite:

    .text
    .globl dot
    .type dot, @function

dot:
    testq %rdi, %rdi
    jle .Lret_zero

    # Initialize accumulator to 0.0
    pxor %xmm0, %xmm0

    # If n is odd, handle the last element first (or first) to make n even
    testq $1, %rdi
    je .Lhandle_even

    # Odd n: handle one element
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance
    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rdi

.Lhandle_even:
    # Now n is even (and >= 0)
    # Process 2 at a time
    testq $2, %rdi
    jb .Lret_accum

.Lloop2:
    # Load x[i], x[i+1]
    movapd (%rsi), %xmm1
    # Load y[i], y[i+1]
    movapd (%rdx), %xmm2
    # Element-wise multiply
    mulpd %xmm2, %xmm1
    # Add to accumulator
    addpd %xmm1, %xmm0

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rdi

    testq $2, %rdi
    jae .Lloop2

.Lret_accum:
    # Need to sum the two doubles in xmm0 to get a scalar result
    # Move upper double to another register and add
    movhlps %xmm0, %xmm1  # xmm1 = upper element of xmm0
    addsd %xmm1, %xmm0     # xmm0 = lower + upper

.Lret_zero:
    ret
