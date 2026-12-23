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
    movq    %rdi, %r8        # save n in r8

    xorpd   %xmm0, %xmm0     # accumulator = 0

    # We'll process in chunks of 2 doubles using SSE2 (mulpd, addpd)
    # First, handle any unaligned remainder to align x and y? 
    # Actually, for double pointers, we should align to 16 bytes for SSE2 efficiency.
    # But since n >= 1 and we don't know alignment, let's use unaligned loads (movupd)
    # which are fine for correctness.

    # Loop: process 2 doubles at a time
    test    $2, %r8
    jz      .Lhandle_odd
    subq    $2, %r8
    # x is at %rsi, y is at %rdx
    movupd  (%rsi), %xmm1
    movupd  (%rdx), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    jmp     .Lcheck_n

.Lhandle_odd:
    # r8 is even, so no 2-double chunk to process first
    jmp     .Lcheck_n

.Lcheck_n:
    test    %r8, %r8
    jz      .Lend

    # Process one double at a time
    # r8 >= 1
    subq    $1, %r8
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx

    # Check if we can process another pair
    test    $2, %r8
    jz      .Lhandle_odd2
    # Can process at least one pair
    subq    $2, %r8
    movupd  (%rsi), %xmm1
    movupd  (%rdx), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx

.Lhandle_odd2:
    test    %r8, %r8
    jnz     .Lcheck_n

.Lend:
    # Result is in xmm0
    ret

    .size dot, .-dot
