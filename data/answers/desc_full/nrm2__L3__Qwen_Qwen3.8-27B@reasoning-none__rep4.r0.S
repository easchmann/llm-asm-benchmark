    .file   "nrm2.s"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # double nrm2(long n, const double *x)
    # System V AMD64 calling convention:
    #   rdi = n (long)
    #   rsi = x (pointer to double)
    # Return value in xmm0

    # Save n in rcx (will be our loop counter)
    mov     rdi, rcx        # wait, that's wrong. Let me redo.

# Let me restart properly.

    # rdi = n
    # rsi = x
    # We'll use:
    #   rdx = counter (counts down from n)
    #   rsi = pointer to current element (we'll advance it)
    #   xmm0 = accumulator for sum of squares

# Actually, let's think about this more carefully.
# We need to compute sqrt(sum(x[i]^2) for i=0..n-1)
# 
# We can do this with a loop. For performance, we could unroll and use FMA,
# but let's keep it straightforward and correct.
#
# Approach:
# - Load each double, multiply by itself, add to accumulator
# - At the end, take sqrt
#
# We need to save/restore callee-saved registers.
# In System V, we don't need to save rbp/rbx/etc if we don't use them,
# but let's be careful.
#
# Let's use:
#   rcx = n (loop counter)
#   rsi = x pointer
#   xmm0 = accumulator (result)
#
# We don't modify rdi, rsi, rdx, rcx, r8, r9, r10, r11 freely... 
# Actually, rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
# We need to preserve rbp, rbx, r12-r15, and the stack.
#
# Since we're only using rsi and rcx (both caller-saved), and xmm0 (caller-saved),
# we don't need to save any callee-saved registers!
# But we do need to align the stack if we push anything. We won't push anything.
#
# Wait, we need to be careful: the stack must be 16-byte aligned when we call into
# anything, but we're not calling anything. However, some instructions or the
# environment might care. Let's just make sure we don't mess with the stack.

    mov     rcx, rdi        # rcx = n
    # rsi is already pointing to x
    xorps   xmm0, xmm0      # accumulator = 0.0

.Lloop:
    test    rcx, rcx
    jle     .Ldone          # if n <= 0, we're done (but n >= 1 per problem)
    
    # Load x[0], x[1], ..., up to 4 at a time for some vectorization
    # Let's do a simple scalar loop first for correctness, then optimize.
    
    # Actually, let's do a simple loop: load, square, add
    movsd   xmm1, [rsi]     # load x[i]
    mulsd   xmm1, xmm1      # x[i]^2
    addsd   xmm0, xmm1      # accumulator += x[i]^2
    add     rsi, 8          # next double
    dec     rcx
    jmp     .Lloop

.Ldone:
    sqrtsd  xmm0, xmm0      # sqrt of accumulator
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
