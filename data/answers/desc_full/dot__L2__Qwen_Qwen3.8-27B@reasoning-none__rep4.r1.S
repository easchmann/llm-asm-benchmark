# dot function: double dot(long n, const double *x, const double *y)
# System V ABI:
#   rdi = n
#   rsi = x
#   rdx = y
#   return value in xmm0

    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # We need to compute sum of x[i]*y[i] for i=0..n-1

    # If n is 0, return 0 (though problem says n >= 1)
    test    %rdi, %rdi
    jz      .Lreturn_zero

    movq    %rdi, %r8        # save n in r8
    xorpd   %xmm0, %xmm0     # accumulator = 0

    # We'll use a simple loop that processes one element at a time first,
    # but let's think about a better approach.
    # 
    # Actually, let me reconsider. The previous code had a bug in the loop logic.
    # Let me write a cleaner version.
    #
    # Strategy: 
    # 1. If n is odd, process one scalar element first, then n becomes even
    # 2. Process remaining elements in pairs using SSE2 (2 doubles at a time)
    #
    # But we need to be careful with alignment. Let's just use unaligned loads.

    # Check if n is odd
    test    $1, %r8
    jz      .Lstart_even

    # n is odd: process one scalar
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8

.Lstart_even:
    # Now r8 is even. Process in chunks of 2 doubles (16 bytes) at a time.
    # r8/2 iterations of the pair loop
    movq    %r8, %rcx
    shrq    $1, %rcx         # rcx = n/2, the number of pairs to process

    test    %rcx, %rcx
    jz      .Ldone

.Lpair_loop:
    movupd  (%rsi), %xmm1
    movupd  (%rdx), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lpair_loop

.Ldone:
    # Now we have the sum of two independent accumulators in xmm0 (low and high)
    # Wait, addpd adds element-wise, so xmm0[0] has sum of all low elements,
    # and xmm0[1] has sum of all high elements. But we want a single scalar sum.
    #
    # Actually, the issue is that mulpd and addpd do element-wise operations.
    # So after processing pairs, xmm0[0] = sum of x[0]*y[0] + x[2]*y[2] + ...
    # and xmm0[1] = sum of x[1]*y[1] + x[3]*y[3] + ...
    # We need to add these two together.

    movhlps %xmm0, %xmm1     # xmm1 = high element of xmm0
    addsd   %xmm1, %xmm0     # xmm0 = low + high = total sum

    ret

.Lreturn_zero:
    xorpd   %xmm0, %xmm0
    ret

    .size dot, .-dot
