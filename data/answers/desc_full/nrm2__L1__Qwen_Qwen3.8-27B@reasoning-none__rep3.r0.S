    .section .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # %rdi = n
    # %rsi = x
    # Returns double in %xmm0

    # Handle the case where n is 0 (though the problem says n >= 1, be safe)
    # But since n >= 1, we can proceed.

    # We'll accumulate the sum of squares in %xmm0
    # Process elements in chunks of 4 using SSE2

    # Initialize sum to 0.0
    movapd  %xmm0, %xmm0

    # Save n in a register
    movq    %rdi, %rcx    # %rcx = n

    # Align pointer? We don't need to align for correctness, just for speed.
    # But let's keep it simple and just loop.

    # Process 4 elements at a time when possible
    # First, handle any initial elements to align (optional for correctness)
    # Let's just do it in chunks of 4, handling remainder at the end.

    # Check if we can do at least 4 elements
    cmpq    $4, %rcx
    jl      .Ltail_start  # If n < 4, go to tail

    # Process 4 at a time
.Lmain_loop:
    # Load 4 doubles from x
    movapd  (%rsi), %xmm1
    movapd  16(%rsi), %xmm2

    # Compute squares
    mulpd   %xmm1, %xmm1
    mulpd   %xmm2, %xmm2

    # Add to accumulator
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0

    # Update pointer and counter
    addq    $32, %rsi
    subq    $4, %rcx

    cmpq    $4, %rcx
    jge     .Lmain_loop

.Ltail_start:
    # Process remaining elements (0 to 3)
    # rcx is the remaining count (0 to 3)
    # We can unroll this
    cmpq    $0, %rcx
    je      .Ldone_sums
    cmpq    $1, %rcx
    jle     .Lone_elem
    cmpq    $2, %rcx
    jle     .Ltwo_elems
    cmpq    $3, %rcx
    jle     .Lthree_elems

    # Should not reach here since n < 4 was handled
    .Ldone_sums:

    # Now %xmm0 contains [s_lo, s_hi]
    # We need to sum these two values
    # Shuffle to add the high part into the low part
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    # Now %xmm0 has the total sum
    # Compute square root
    sqrtsd  %xmm0, %xmm0

    ret

.Lone_elem:
    # One element remaining
    movsd   (%rsi), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0
    jmp     .Ldone_sums

.Ltwo_elems:
    # Two elements remaining
    movlpd  (%rsi), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0
    jmp     .Ldone_sums

.Lthree_elems:
    # Three elements remaining
    # Load 2 at a time? Or just do one at a time
    # Let's do: first 2 as a pair, then 1
    movlpd  (%rsi), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0
    movsd   16(%rsi), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0
    jmp     .Ldone_sums
