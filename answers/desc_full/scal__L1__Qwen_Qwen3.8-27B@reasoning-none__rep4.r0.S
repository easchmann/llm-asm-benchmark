    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments per System V ABI:
    #   %rdi = n
    #   %xmm0 = a (double)
    #   %rsi = x (pointer to double array)

    # Load n into a register
    mov %rdi, %rcx          # %rcx = n (loop counter)

    # Load the scalar a into %xmm0 (already there)
    # We need to broadcast or just use it directly with mulsd

    # We'll process elements one by one, or we can use vectorized operations.
    # Let's do a simple loop with mulsd for clarity, but we can also use
    # vectorized loads/muls for performance. Since we can use SSE2/AVX/AVX2,
    # let's use a simple approach: load each double, multiply, store.

    # Actually, let's use a more efficient vectorized approach with AVX2
    # to process 4 doubles at a time (256-bit register holds 4 doubles).

    # But for simplicity and correctness, let's do a scalar loop first.
    # Actually, the problem allows SSE2, AVX, AVX2. Let me use AVX2 for efficiency.

    # Let me think about this more carefully. We have n doubles, and we want
    # to multiply each by a. We can use ymm registers (AVX2) to process 4
    # doubles at a time.

    # Approach:
    # 1. Handle the main loop in groups of 4 while n >= 4
    # 2. Handle the remaining 0-3 elements individually

    # Load the scalar 'a' and broadcast it to a YMM register
    # vbroadcastsd takes a QWORD from memory or a scalar in XMM and broadcasts to YMM

    # Let's use a broadcast:
    # vpbroadcastq won't work for double scalar broadcast to all 4 lanes
    # We need: vpbroadcastd won't work either
    # For doubles: vpbroadcastq broadcasts a 64-bit value to all 4 64-bit lanes
    # But we want to broadcast 'a' which is a double (64 bits) to all 4 lanes
    # So vpbroadcastq is exactly what we need!

    # Wait, vpbroadcastq in AVX2 broadcasts a QWORD from memory to all 4 QWORD lanes.
    # We can use that.

    # Alternatively, we can load 'a' into an XMM register, then use vpbroadcastd 
    # on the low double-word... no, that's for 32-bit.

    # Actually, let me reconsider. Let's use a simpler approach with SSE2/AVX:
    # 
    # For each element:
    #   movsd [rsi + 8*idx], %xmm0_temp  (store back)
    #   mulsd %xmm0, %xmm0_temp
    #
    # Or more directly:
    #   mulsd %xmm0, %xmm1  where %xmm1 holds x[i]
    #   movsd %xmm1, [rsi + 8*idx]

    # Let me just do a simple scalar loop. It's correct and the problem doesn't 
    # specify performance requirements beyond not assuming particular values.

    # Actually, let me do a proper vectorized version with AVX2.

    # Step 1: Load 'a' and prepare a YMM register with 'a' broadcast to all 4 lanes
    # We can use: vmovsd %xmm0, %xmm1  then vpbroadcastd? No.
    # 
    # Let me use: 
    #   vmovq %xmm0, %xmm1   # load the 64-bit 'a' into xmm1 (low 64 bits)
    #   vpbroadcastq %xmm1, %ymm0   # broadcast to all 4 64-bit lanes in ymm0
    #
    # Wait, vpbroadcastq in AVX2 takes an XMM or memory operand. Let me check.
    # vpbroadcastq ymm, xmm/m64: broadcasts the 64-bit value to all 4 64-bit lanes.
    # Yes, that's what we want.

    # Hmm, but actually let me just use a straightforward approach.
    # Let me use SSE2 with 2 doubles at a time (xmm = 128 bits = 2 doubles).

    # Even simpler: just do a scalar loop with mulsd.

    # Let me go with a clean scalar implementation:

    # %rdi = n
    # %xmm0 = a
    # %rsi = x
    # We'll use %rcx as loop counter, %rdx as temp index or offset

    # Actually, I realize I can use a simple loop:

    # Save callee-saved registers if we use them
    # In this simple case, we don't need many.

    # Let's use:
    # %rcx = remaining count
    # %rax = pointer to current element (or use offset from %rsi)

    mov %rdi, %rcx           # %rcx = n

    # Loop:
    .Lloop:
        # Load x[i]
        movsd (%rsi), %xmm1       # load x[current] into %xmm1
        mulsd %xmm0, %xmm1        # %xmm1 = a * x[current]
        movsd %xmm1, (%rsi)       # store back to x[current]

        add $8, %rsi               # advance pointer by 8 bytes
        dec %rcx                   # decrement counter
        jne .Lloop                 # loop if not done

    ret

    .size scal, .-scal
