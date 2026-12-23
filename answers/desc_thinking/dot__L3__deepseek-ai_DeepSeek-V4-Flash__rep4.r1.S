    .text
    .globl dot
dot:
    # System V calling convention:
    #   rdi = n (long)
    #   rsi = x (const double*)
    #   rdx = y (const double*)
    # Returns in xmm0

    xorps   %xmm0, %xmm0          # accumulate partial sums in xmm0

    # Check if n >= 4 for vectorized path
    cmp     $4, %rdi
    jl      .Lscalar

    # Vectorized loop: process 4 doubles at a time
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
    # At this point:
    # - If n < 4, xmm0 already holds the correct scalar result
    # - If n >= 4, ymm0 holds four partial sums
    # Need to reduce ymm0 to scalar if we used the vector path

    # Check if we used the vector path by looking at whether rdi is still >= 0
    # Actually, we can just check if the original n was >= 4 by having a flag
    # Simpler: just verify whether we jumped to scalar from vector or from start
    # We'll use a register to track that. Let's use r8 as a flag.
    
    # Restore original n check: we know n was passed in rdi, but we've modified it.
    # Let's save original n at the start.
    push    %rdi                   # save original n
    # Actually, we can simplify: just always reduce if rdi is not the original
    # But since we modify rdi, let's just use a different approach:
    
    # The problem: we need to know if vector loop was executed.
    # We can test if the original n >= 4 by checking a saved flag.
    # But a simpler approach: only do the reduction if n was >= 4.
    # We'll save original n in r8 at the start.
    
    # Let's restart with proper flag:
    
    # Actually, let me rewrite the whole function more carefully:

    # The bug was: when n >= 4, we reduce ymm0, but then we also run scalar
    # loop which adds to xmm0 (which contains the reduced value) - that is wrong
    # because xmm0 should be the accumulator for scalar only.
    
    # The real fix: use a separate accumulator for scalar, or handle reduction
    # before scalar. Let me restructure.

    # I'll use a cleaner approach: process vector, reduce, then scalar.

    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    xorps   %xmm0, %xmm0          # final accumulator

    # If n < 4, go directly to scalar
    cmp     $4, %rdi
    jl      .Lscalar_only

    # Vector loop for chunks of 4
.Lvec:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmp     $4, %rdi
    jge     .Lvec

    # Reduce ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vzeroupper

    # If n == 0, done
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_only:
    # Scalar loop for remaining elements
.Lscalar:
    movsd   (%rsi), %xmm2
    mulsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar

.Ldone:
    ret
.size dot, .-dot
