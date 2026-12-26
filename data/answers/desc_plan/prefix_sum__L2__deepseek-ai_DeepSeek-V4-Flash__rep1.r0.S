    .text
    .globl prefix_sum

prefix_sum:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp

    # rdi = n, rsi = a, rdx = out
    # Compute loop counts
    movq    %rdi, %rbp          # rbp = n (original n)
    movq    %rdi, %rbx          # rbx = n
    andq    $-4, %rbx           # rbx = n & ~3 (largest multiple of 4 <= n)
    xorq    %r8, %r8            # r8 = element index (0)
    vpxor   %ymm0, %ymm0, %ymm0 # running prefix sum = 0

    # Main vector loop: while (r8 < rbx)
    cmpq    %rbx, %r8
    jae     .L_scalar_tail

.L_vector_loop:
    # Load 4 longs from a + r8*8
    vmovdqu (%rsi,%r8,8), %ymm1

    # ---- horizontal prefix within the vector ----
    # shift by 1 element: valignd imm8=8 (bytes) => moves bytes right, zeroing leftmost lane
    vpermq   $0x39, %ymm1, %ymm2   # ymm2 = [0, e3, e2, e1]  (lane shuffle)
    vpaddq   %ymm2, %ymm1, %ymm1   # ymm1 = [e1, e1+e2, e2+e3, e3+e4] actually check: lane0 gets e1, lane1 gets e1+e2, etc.
    # More precise: after vpermq (0x39 = 00 11 10 01), lane order becomes [3,0,1,2] of original.
    # We'll instead use valignd for byte shift:
    vmovdqa  %ymm1, %ymm2          # copy
    vpalignr $8, %ymm2, %ymm2, %ymm2  # ymm2 = shifted right by 8 bytes (one long), i.e., [0, e0, e1, e2]
    vpaddq   %ymm2, %ymm1, %ymm1   # now ymm1 = [e0, e0+e1, e1+e2, e2+e3]
    vmovdqa  %ymm1, %ymm2
    vpalignr $16, %ymm2, %ymm2, %ymm2 # shift right by 16 bytes (two longs) -> [0,0,e0,e0+e1]
    vpaddq   %ymm2, %ymm1, %ymm1   # ymm1 = [e0, e0+e1, e0+e1+e2, e0+e1+e2+e3]

    # ---- add running prefix (ymm0) ----
    vpaddq   %ymm0, %ymm1, %ymm1

    # store to out
    vmovdqu  %ymm1, (%rdx,%r8,8)

    # update running prefix = last element (highest lane) broadcast to all lanes
    vpermq   $0xFF, %ymm1, %ymm0   # broadcast lane 3 (highest) to all lanes

    # advance index
    addq     $4, %r8
    cmpq     %rbx, %r8
    jb       .L_vector_loop

.L_scalar_tail:
    # remaining = n - r8  ( = rbp - r8 )
    movq     %rbp, %rcx
    subq     %r8, %rcx             # remaining count
    jz       .L_done

    # scalar running sum = 0 (we keep in rax)
    xorq     %rax, %rax

.L_scalar_loop:
    movq     (%rsi,%r8,8), %r9
    addq     %r9, %rax
    movq     %rax, (%rdx,%r8,8)
    incq     %r8
    decq     %rcx
    jnz      .L_scalar_loop

.L_done:
    vzeroupper                     # clear upper bits of ymm registers (just good practice)
    popq     %rbp
    popq     %rbx
    ret
