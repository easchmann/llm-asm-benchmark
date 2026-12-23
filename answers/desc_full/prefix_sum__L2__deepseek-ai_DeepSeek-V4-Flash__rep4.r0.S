    .text
    .globl prefix_sum
prefix_sum:
    # System V: rdi = n, rsi = a, rdx = out
    # out_i = sum_{j=0}^{i} a_j

    testq   %rdi, %rdi
    jle     .Ldone                      # n <= 0

    cmpq    $4, %rdi
    jl      .Lscalar                    # n < 4 -> scalar

    # Vector loop: process 4 longs at a time using SSE2 (128-bit) or AVX2 (256-bit)?
    # We'll use SSE2 for 128-bit, AVX2 for 256-bit. But since requirement says "may use AVX/AVX2",
    # we can use AVX2 for 4-long (actually 4*8=32 bytes) which is 256-bit? No, 4 longs = 32 bytes.
    # AVX2 registers are 256-bit=32 bytes, exactly 4 longs. Let's use AVX2.
    # Check alignment? Not necessary, but we can use unaligned loads/stores.

    # First scalar until out pointer is 32-byte aligned? Not needed, just process all vector.

    # We'll handle remainder after vector loop.

    # AVX2: process 4 longs per iteration.
    movq    %rdi, %rcx
    shrq    $2, %rcx                    # number of 4-long chunks = n/4
    jz      .Lremainder                 # if zero, go to remainder

    vpxor   %ymm0, %ymm0, %ymm0         # running sum (vector of 4 longs)
    xorl    %r8d, %r8d                  # index i

.Lloop4:
    vmovdqu (%rsi,%r8,8), %ymm1         # load a[i..i+3]
    vpaddq  %ymm1, %ymm0, %ymm0         # running sum += a
    vmovdqu %ymm0, (%rdx,%r8,8)         # store out[i..i+3]
    addq    $4, %r8
    decq    %rcx
    jnz     .Lloop4

    # Handle remainder (n % 4)
.Lremainder:
    movq    %rdi, %rcx
    andq    $3, %rcx                    # remainder = n & 3 = n % 4
    jz      .Ldone

    # For remainder, we need the current prefix sum value. 
    # We have the last vector sum in ymm0, but we need the scalar prefix sum up to that point.
    # Let's extract the last element of ymm0 (which is the sum of all elements processed so far).
    vpermq  $0b11111111, %ymm0, %ymm1   # broadcast the last 64-bit element across all lanes (but we only need one)
    vmovq   %xmm1, %rax                 # rax = sum of all previous elements (the last one)
    # Actually, we need the *total* sum so far = sum of a[0..i-1] where i is the remainder start index.
    # Since we processed r8 multiples of 4, the last vector sum's last element is sum of a[0..r8-1].
    # So rax = that sum.

    # Now process remainder elements (0,1,2,3) one by one
    xorl    %r9d, %r9d                  # offset within remainder
.Lremloop:
    movq    (%rsi,%r8,8), %rcx          # load a[i]
    addq    %rcx, %rax                  # add to running sum
    movq    %rax, (%rdx,%r8,8)          # store
    incq    %r8
    incq    %r9
    cmpq    %r9, %rdi                    # actually remainder count is in rcx (original) but we used rcx above, so let's use another reg
    # Better: keep remainder count in r10
    # We'll redo.

    # Let's restructure for clarity.

    # Actually, we can do scalar loop for remainder using a separate register for count.
    # But the above is messy. Let's rewrite the whole function cleanly.

    # I'll write a clean version:

    # Check n<4 -> scalar
    # Vector loop with 4 longs, then scalar remainder.

    # We'll need to ensure we handle the case n<4 at the start.

    # Let me write the complete code properly.

    # Start over:

    # Keep n in rdi, a in rsi, out in rdx.

    movq    %rdi, %rax
    shrq    $2, %rax                    # vector chunks = n/4
    je      .Lremainder_clean           # if zero, skip vector

    vpxor   %ymm0, %ymm0, %ymm0         # running sum
    xorl    %r8d, %r8d                  # i = 0

.Lvector_loop:
    vmovdqu (%rsi,%r8,8), %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%r8,8)
    addq    $4, %r8
    decq    %rax
    jnz     .Lvector_loop

.Lremainder_clean:
    # r8 = number of elements processed (multiple of 4)
    movq    %rdi, %rcx
    andq    $3, %rcx                    # remainder count
    jz      .Ldone

    # Compute the current prefix sum so far: it's the last element of ymm0.
    # If no vector iterations were done, ymm0 is zero (since we zeroed it).
    # If some iterations, we have the sum of all 4-blocks.
    vpermq  $0b11111111, %ymm0, %ymm1
    vmovq   %xmm1, %rax                 # rax = total sum so far
    # But careful: if we didn't run the vector loop, ymm0 is zero, so rax=0, correct.

    # Process remainder elements
    xorl    %r9d, %r9d                  # local index within remainder

.Lremainder_loop:
    movq    (%rsi,%r8,8), %r10          # load a[i]
    addq    %r10, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    incq    %r9
    cmpq    %r9, %rcx
    jne     .Lremainder_loop

    jmp     .Ldone

.Lscalar:
    # n < 4, just do scalar
    xorl    %eax, %eax                  # sum = 0
    xorl    %r8d, %r8d                  # i = 0
.Lscalar_loop:
    addq    (%rsi,%r8,8), %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %r8, %rdi
    jg      .Lscalar_loop
    # fallthrough to done

.Ldone:
    vzeroupper                          # clear ymm state (since we used ymm regs)
    ret
.size prefix_sum, .-prefix_sum
