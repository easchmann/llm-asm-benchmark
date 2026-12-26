# axpy: y = a*x + y
# void axpy(long n, double a, const double *x, double *y)
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = a
#   rsi = x
#   rdx = y

    .globl axpy
    .type  axpy, @function

axpy:
    # Prologue
    pushq   %rbx                  # save callee-saved rbx
    movq    %rdi, %rbx            # rbx = n (loop counter)

    # Broadcast a to ymm0 (4 lanes) and ensure xmm0 has a in both lanes for SSE
    # xmm0 already contains a (scalar). vbroadcastsd ymm0, xmm0 puts a in all 4 lanes of ymm0
    # The lower 128 bits of ymm0 (xmm0) now contain a in both 64-bit lanes.
    vbroadcastsd %xmm0, %ymm0

    # Handle the case where n < 4 directly by falling through to smaller loops
    # But first, check if n >= 4 for the main AVX loop

    cmpq    $4, %rbx
    jl      .Lsse_loop            # if n < 4, skip to SSE/Scalar handling

.Lavx_loop:
    # Process 4 elements
    # ymm0 = a (broadcasted)
    # Load 4 doubles from x (%rsi)
    vmovupd %ymm0, %ymm1          # temp for a (not strictly needed if we use ymm0 directly, but let's be explicit)
    vmovupd (%rsi), %ymm2         # load x[0..3]
    vmulpd  %ymm2, %ymm0, %ymm2   # ymm2 = a * x
    vmovupd (%rdx), %ymm3         # load y[0..3]
    vaddpd  %ymm2, %ymm3, %ymm3   # ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)         # store back to y

    addq    $32, %rsi             # x += 4 * 8 bytes
    addq    $32, %rdx             # y += 4 * 8 bytes
    subq    $4, %rbx              # n -= 4

    cmpq    $4, %rbx
    jge     .Lavx_loop            # if n >= 4, continue AVX loop

.Lsse_loop:
    # Check if n >= 2
    cmpq    $2, %rbx
    jl      .Lscalar_tail         # if n < 2, go to scalar tail

    # Process 2 elements
    # xmm0 has a in both lanes (from vbroadcastsd side effect on lower 128 bits)
    vmovupd (%rsi), %xmm1         # load x[0..1]
    vmulpd  %xmm1, %xmm0, %xmm1   # xmm1 = a * x
    vmovupd (%rdx), %xmm3         # load y[0..1]
    vaddpd  %xmm1, %xmm3, %xmm3   # xmm3 = a*x + y
    vmovupd %xmm3, (%rdx)         # store back to y

    addq    $16, %rsi             # x += 2 * 8 bytes
    addq    $16, %rdx             # y += 2 * 8 bytes
    subq    $2, %rbx              # n -= 2

    jmp     .Lsse_loop            # re-check if more SSE work? 
                                  # Actually, since we only come here from AVX loop exit (n was < 4) 
                                  # or direct entry, and we decrement by 2, we can just fall through 
                                  # or use a branch. Let's simplify: since we know n was < 4 before entering 
                                  # this block from AVX, n is either 0, 1, 2, or 3.
                                  # If n was 2 or 3, after subtracting 2, n is 0 or 1.
                                  # If n was 0 or 1 initially, we wouldn't enter this block.
                                  # So actually, we don't need a loop here. Just one iteration max?
                                  # Wait: if initial n=3, AVX skipped, SSE loop runs once (n becomes 1).
                                  # If initial n=2, SSE loop runs once (n becomes 0).
                                  # So we don't need to loop back. Just fall through.
                                  # But what if we entered with n=6? No, AVX handles >=4.
                                  # What if we entered with n=4? AVX runs once, n=0. Skips SSE.
                                  # What if n=5? AVX runs once, n=1. Skips SSE.
                                  # So the SSE block is only executed at most once? 
                                  # Let's re-evaluate: 
                                  # The condition to enter SSE loop is n >= 2.
                                  # We can only enter here if n < 4 (from AVX exit) OR if we start with n < 4.
                                  # So n is in {2, 3}. After processing, n becomes {0, 1}.
                                  # So no need to loop. Let's just do it once and fall through.
                                  # However, the label .Lsse_loop suggests a loop. Let's make it a simple block 
                                  # or keep the jump but it will exit immediately on second check.
                                  # To be safe and clear, let's just do it as a single pass since we know 
                                  # the remaining count is < 4.
                                  # Actually, let's just fall through. The jmp .Lsse_loop would cause 
                                  # an infinite loop if n became negative or if we didn't check properly.
                                  # Since we sub 2 and n was 2 or 3, new n is 0 or 1. 
                                  # cmpq $2, %rbx would fail, so it's safe. But unnecessary branch.
                                  # Let's just remove the loop back and fall through.
    
    # Fall through to scalar tail check

.Lscalar_tail:
    cmpq    $1, %rbx
    jne     .Lepilogue            # if n != 1, we're done

    # Process 1 element
    vmovsd  (%rsi), %xmm1         # load x[0]
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = a * x (xmm0 low lane has a)
    vmovsd  (%rdx), %xmm3         # load y[0]
    vaddsd  %xmm1, %xmm3, %xmm3   # xmm3 = a*x + y
    vmovsd  %xmm3, (%rdx)         # store back to y

.Lepilogue:
    popq    %rbx                  # restore rbx
    ret

    .size  axpy, .-axpy
