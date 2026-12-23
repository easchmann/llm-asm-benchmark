    .file   "scal.S"
    .globl  scal
    .type   scal, @function

scal:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rsi = x (double *)
    
    # Save a in a register we can reuse. 
    # We need to keep a around for the multiply.
    # Let's use %xmm1 to hold a, and load it from %xmm0.
    # Actually, per ABI, a is passed in %xmm0. We can just use %xmm0 directly.
    # But we need to make sure we don't clobber it. We'll use it as the multiplier.
    
    # Check if n <= 0. If so, return immediately.
    # The problem says n >= 1, but let's be safe? The spec says "n is at least 1", so we can assume n >= 1.
    # However, it's good practice to handle edge cases. But since n >= 1 is guaranteed, we can skip the check.
    # Let's just go straight into the loop.
    
    # We'll use a loop counter.
    # %rcx = loop counter (i)
    # %rsi = pointer to current element
    # %xmm0 = a (scalar)
    
    # Initialize counter
    xorl    %ecx, %ecx          # i = 0
    
    # Load a into a temporary register to avoid clobbering %xmm0 if needed?
    # Actually, we can just use %xmm0 directly as the multiplier in vmulsd.
    
    # Loop
.Lloop:
    # Check if i >= n
    cmpq    %rdi, %rcx
    jge     .Lend
    
    # Load x[i]
    movsd   8*(%rsi, %rcx, 8), %xmm1
    
    # Multiply by a
    vmulsd  %xmm0, %xmm1, %xmm1
    
    # Store back
    movsd   %xmm1, 8*(%rsi, %rcx, 8)
    
    # Increment i
    incq    %rcx
    jmp     .Lloop
    
.Lend:
    ret
    
    .size   scal, .-scal
    .section .note.GNU-stack,"",@progbits
