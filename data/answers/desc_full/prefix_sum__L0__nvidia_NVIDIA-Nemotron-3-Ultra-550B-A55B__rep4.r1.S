.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = a (const long *)
    # rdx = out (long *)

    testq   %rdi, %rdi          # if n == 0 return (though n >= 1 per spec)
    jz      .Lreturn

    xorq    %rax, %rax          # i = 0 (element index)
    xorq    %rcx, %rcx          # s = 0 (running sum)
    movq    %rdi, %r8           # r8 = n
    andq    $-2, %r8            # r8 = n & ~1 (largest multiple of 2 <= n)
    jz      .Lscalar            # if n < 2, skip vector loop

.Lvector_loop:
    # Load 2 elements (128 bits) from a
    movdqu  (%rsi, %rax, 8), %xmm0

    # Inclusive prefix sum within the vector (2 x int64)
    # Step 1: add element i and i-1 (distance 1)
    pslldq  $8, %xmm0           # shift left by 8 bytes (1 element)
    paddq   %xmm0, %xmm0        # add shifted to original? No, need original.
    # Correct sequence:
    # xmm0 = [a1, a0]
    # movdqa %xmm0, %xmm1
    # pslldq $8, %xmm1         # [0, a1]
    # paddq %xmm1, %xmm0       # [a1, a0+a1]
    
    # Let's redo load and compute carefully.
    # We need original values for the shift.
    # xmm0 has [a[i+1], a[i]] (little endian: low address in low bits)
    # Want [a[i], a[i]+a[i+1]]? No, prefix sum is inclusive scan.
    # Input: a0, a1. Output: a0, a0+a1.
    # Load: xmm0 = [a1, a0] (qword 1, qword 0)
    # Copy to xmm1
    movdqa  %xmm0, %xmm1
    # Shift xmm1 left by 8 bytes: [0, a1]
    pslldq  $8, %xmm1
    # Add to xmm0: [a1, a0+a1] -> Wait.
    # xmm0 = [a1, a0]
    # xmm1 = [0, a1]
    # paddq -> [a1, a0+a1]. This is wrong order for store? Store writes [a1, a0+a1] to memory.
    # Memory expects out[i] = a0, out[i+1] = a0+a1.
    # So we need xmm0 = [a0+a1, a0] before store? No, movdqu stores low 64b to low address.
    # If xmm0 = [high, low], store writes low to [base], high to [base+8].
    # We want out[i] = a0, out[i+1] = a0+a1.
    # So register should hold [a0+a1, a0] (high=out[i+1], low=out[i]).
    
    # Load a[i], a[i+1] -> xmm0 = [a[i+1], a[i]]
    # xmm1 = xmm0 shifted left 8 -> [0, a[i+1]]
    # paddq xmm1, xmm0 -> [a[i+1], a[i]+a[i+1]]
    # This gives low = a[i]+a[i+1], high = a[i+1]. Wrong.
    
    # Need shift right? psrldq.
    # xmm0 = [a1, a0]
    # xmm1 = xmm0 shifted right 8 -> [a0, 0]? No, psrldq shifts right (towards lower significance).
    # xmm0 = [a1, a0] (qword1, qword0)
    # psrldq $8, %xmm1 -> [0, a1]? No.
    # Intel: PSRLDQ shifts bytes right. [a1, a0] -> [0, a1].
    # PSLLDQ shifts bytes left. [a1, a0] -> [a0, 0].
    
    # Let's use PSLLDQ (shift left).
    # xmm0 = [a1, a0]
    # xmm1 = xmm0
    # pslldq $8, %xmm1  -> [a0, 0]
    # paddq %xmm1, %xmm0 -> [a1+a0, a0]
    # Result xmm0 = [a0+a1, a0]. Low qword = a0 (out[i]), High qword = a0+a1 (out[i+1]).
    # Store xmm0 -> correct.
    
    movdqu  (%rsi, %rax, 8), %xmm0   # Load a[i], a[i+1] -> [a[i+1], a[i]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1                # [a[i], 0]
    paddq   %xmm1, %xmm0             # [a[i]+a[i+1], a[i]]

    # Broadcast running sum 's' (in rcx) to both lanes
    movq    %rcx, %xmm1              # xmm1 = [0, s] (movq zero-extends to 128b? No, movq r64, xmm moves to low 64b, zero upper)
    # Actually `movq %rcx, %xmm1` sets low 64 bits, zeros high 64 bits.
    # We need [s, s].
    punpcklqdq %xmm1, %xmm1          # [s, s] (interleave low qwords)
    # Or: pshufd $0, %xmm1, %xmm1 (but that's for dwords). For qwords: punpcklqdq or vbroadcastsd (AVX).
    # SSE2: punpcklqdq %xmm1, %xmm1 works. Input [0, s] -> [s, s].
    
    paddq   %xmm1, %xmm0             # Add running sum: [a[i]+a[i+1]+s, a[i]+s]

    # Store 2 results to out
    movdqu  %xmm0, (%rdx, %rax, 8)

    # Update running sum 's' with the last element of this chunk (index 1, high qword)
    # xmm0 high qword is at offset 8.
    movq    8(%rdx, %rax, 8), %rcx   # Load out[i+1] into rcx (running sum)

    # Advance index by 2
    addq    $2, %rax
    cmpq    %r8, %rax
    jne     .Lvector_loop

.Lscalar:
    # Handle remaining 1 element (if n was odd)
    # rdi = original n, rax = processed count
    subq    %rax, %rdi          # rdi = remaining count
    jz      .Lreturn

.Lscalar_loop:
    movq    (%rsi, %rax, 8), %r8  # load a[i]
    addq    %r8, %rcx             # s += a[i]
    movq    %rcx, (%rdx, %rax, 8) # out[i] = s
    incq    %rax
    decq    %rdi
    jne     .Lscalar_loop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
