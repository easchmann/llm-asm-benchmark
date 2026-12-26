.globl dot
dot:
    # rdi = n (long), rsi = x (const double*), rdx = y (const double*)
    # returns dot product in xmm0

    xorps %xmm0, %xmm0          # final scalar accumulator (result)
    xorps %xmm1, %xmm1          # AVX accumulator (4 doubles)
    xorps %xmm5, %xmm5          # SSE tail accumulator (2 doubles)
    
    movq %rdi, %r8              # loop counter = n
    shrq $2, %r8                # n/4 for main vector loop
    movq %rdi, %r9              # remainder count = n
    andq $3, %r9                # n % 4

    testq %r8, %r8
    jz .Ltail_loop              # if n < 4, go to tail

    # Main AVX loop: process 4 doubles at a time
    .Lmain_loop:
        vmovupd (%rsi), %ymm2       # load 4 doubles from x
        vmovupd (%rdx), %ymm3       # load 4 doubles from y
        vmulpd %ymm3, %ymm2, %ymm2  # multiply elementwise
        vaddpd %ymm2, %ymm1, %ymm1  # accumulate
        addq $32, %rsi               # advance x by 4 doubles
        addq $32, %rdx               # advance y by 4 doubles
        decq %r8
        jnz .Lmain_loop

    # Horizontal reduction of ymm1 to xmm1 (128-bit containing 2 doubles)
    vextractf128 $1, %ymm1, %xmm4   # upper 2 doubles to xmm4
    vaddpd %xmm4, %xmm1, %xmm1      # xmm1 = lower + upper (2 doubles)
    # Now xmm1 contains the sum of all 4 doubles in two lanes

    # Tail loop: handle remaining 0..3 elements
    .Ltail_loop:
        cmpq $2, %r9
        jl .Ltail_one               # if remainder < 2, go to scalar

        # Process 2 doubles with SSE, accumulate in xmm5
        movupd (%rsi), %xmm2        # load 2 doubles from x
        movupd (%rdx), %xmm3        # load 2 doubles from y
        mulpd %xmm3, %xmm2          # multiply elementwise
        addpd %xmm2, %xmm5          # add to SSE tail accumulator
        addq $16, %rsi               # advance x by 2 doubles
        addq $16, %rdx               # advance y by 2 doubles
        subq $2, %r9

    .Ltail_one:
        cmpq $1, %r9
        jl .Lcombine                # if no more elements, combine

        # Process 1 double with scalar into xmm0
        movsd (%rsi), %xmm2         # load 1 double from x
        movsd (%rdx), %xmm3         # load 1 double from y
        mulsd %xmm3, %xmm2          # multiply
        addsd %xmm2, %xmm0          # add to final scalar accumulator

    .Lcombine:
        # Combine xmm1 (from AVX), xmm5 (SSE tail), and xmm0 (scalar tail)
        # First reduce xmm1 (2 doubles) to scalar in xmm1 low
        vunpckhpd %xmm1, %xmm1, %xmm4   # extract high double of xmm1
        vaddsd %xmm4, %xmm1, %xmm1      # xmm1 = low + high of AVX result
        
        # Add SSE accumulator xmm5 (2 doubles) - reduce to scalar
        vunpckhpd %xmm5, %xmm5, %xmm4   # extract high double of xmm5
        vaddsd %xmm4, %xmm5, %xmm5      # xmm5 = low + high of SSE tail

        # Add all accumulators: xmm1 + xmm5 + xmm0
        vaddsd %xmm5, %xmm1, %xmm1      # xmm1 = AVX + SSE tail
        vaddsd %xmm0, %xmm1, %xmm0      # xmm0 = final result

    .Ldone:
        ret
