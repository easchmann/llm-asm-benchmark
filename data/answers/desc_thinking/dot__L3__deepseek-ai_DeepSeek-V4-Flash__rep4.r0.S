    .text
    .globl dot
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns in xmm0

    xorps   %xmm0, %xmm0          # accumulate partial sums in xmm0
    xorps   %xmm1, %xmm1          # second accumulator for 4-way unroll

    # Check if n >= 8 for vectorized path
    cmp     $8, %rdi
    jl      .Lscalar

    # Align loop for main vectorized part (process 4 doubles at a time)
.Lvector_loop:
    cmp     $4, %rdi
    jl      .Lscalar

    vmovupd (%rsi), %ymm2          # load 4 x values
    vmovupd (%rdx), %ymm3          # load 4 y values
    vmulpd  %ymm3, %ymm2, %ymm2    # multiply element-wise
    vaddpd  %ymm2, %ymm0, %ymm0    # accumulate into ymm0

    addq    $32, %rsi              # advance x by 4 doubles (32 bytes)
    addq    $32, %rdx              # advance y by 4 doubles
    subq    $4, %rdi               # decrement count by 4
    jmp     .Lvector_loop

.Lscalar:
    # Scalar loop for remaining elements (n < 4)
    testq   %rdi, %rdi
    jle     .Ldone
.Lscalar_loop:
    movsd   (%rsi), %xmm2          
    mulsd   (%rdx), %xmm2          
    addsd   %xmm2, %xmm0           
    addq    $8, %rsi               
    addq    $8, %rdx               
    decq    %rdi                   
    jnz     .Lscalar_loop

.Ldone:
    # At this point ymm0 holds four partial sums (two if n<2 etc.)
    # Need to reduce to a single sum.
    # We'll use SSE to reduce the ymm0 to xmm0.
    vzeroupper                     # clear upper halves of YMM registers
    vextractf128 $1, %ymm0, %xmm1  # extract upper 2 doubles to xmm1
    addpd   %xmm1, %xmm0           # add upper and lower halves
    # Now xmm0 has two partial sums (low and high)
    movhlps %xmm0, %xmm1           # move high double from xmm0 to xmm1
    addsd   %xmm1, %xmm0           # add the two doubles
    ret
.size dot, .-dot
