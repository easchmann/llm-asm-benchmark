    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    xorps   %xmm0, %xmm0          # accumulator = 0.0
    
    # Compute main loop count and remainder
    movq    %rdi, %rax            # rax = n
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rax              # rax = n / 4 (main iterations)
    andq    $3, %rcx              # rcx = n % 4 (tail count)
    
    # Check if there are any 4-element iterations
    testq   %rax, %rax
    je      .tail_loop             # if zero, skip main loop
    
    # Main AVX loop: process 4 doubles per iteration
    xorl    %r8d, %r8d            # byte offset = 0
    shlq    $5, %rax              # rax = main_count * 32 (byte limit)
    
.Lmain_loop:
    vmovupd (%rsi, %r8), %ymm2    # load 4 doubles from x
    vmovupd (%rdx, %r8), %ymm3    # load 4 doubles from y
    vmulpd  %ymm2, %ymm3, %ymm1   # multiply element-wise
    vaddpd  %ymm1, %ymm0, %ymm0   # add to accumulator
    addq    $32, %r8              # advance offset by 32 bytes
    cmpq    %rax, %r8
    jl      .Lmain_loop
    
    # Process remaining scalar elements
.tail_loop:
    testq   %rcx, %rcx            # any tail elements?
    je      .reduce                # if none, skip
    
    # Offset is already at correct position (r8 from above, or 0 if no main loop)
    # But if main loop was skipped, r8 is still 0 from earlier initialization
    # Handle case where main loop was entered: r8 points past main loop
    # If main loop was skipped, r8 = 0 (from movq rax, which was n/4 * 32 = 0)
    # We need to ensure r8 is correct: either 32*main_count or 0
    
    # If main loop ran, r8 already has offset. If not, r8 = 0 from earlier.
    # But if main loop ran, we may have r8 = 32*main_count
    # We need to adjust if main loop didn't run but r8 might be garbage
    # Simplest: recompute offset from scratch
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = (n & ~3) = main_count * 4
    shlq    $3, %rax              # rax = (n & ~3) * 8 = byte offset for tail start
    movq    %rax, %r8
    
.Lscalar_tail:
    movsd   (%rsi, %r8), %xmm2    # load 1 double from x
    movsd   (%rdx, %r8), %xmm3    # load 1 double from y
    mulsd   %xmm3, %xmm2          # multiply
    addsd   %xmm2, %xmm0          # add to accumulator
    addq    $8, %r8               # advance 8 bytes
    decl    %ecx
    jnz     .Lscalar_tail
    
.reduce:
    # Horizontal reduction of ymm0 (4 partial sums) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1 # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # add lower+upper halves
    
    # Now xmm0 has [sum0+sum2, sum1+sum3, ?, ?]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # move element 1 to position 0
    vaddsd  %xmm1, %xmm0, %xmm0      # final scalar sum
    
    vzeroupper                      # clear upper bits of YMM registers
    ret

    .size dot, .-dot
