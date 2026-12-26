.text
.globl popcount
.type popcount, @function
.align 32
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    # If n == 0, nothing to do (problem says n>=1, but safe)
    testq   %rdi, %rdi
    jle     .Ldone

    # Use registers:
    # rdi = remaining count
    # rsi = src pointer
    # rdx = dst pointer
    # r8  = vector of popcounts per byte (constant)
    # r9  = loop counter / temp
    # r10 = temp
    # r11 = temp
    # xmm0-xmm7 = vector temporaries
    # ymm0-ymm7 = vector temporaries (AVX2)

    # Load the popcnt byte lookup table into ymm8 (broadcasted)
    # Table: popcount for each byte value 0..255
    # We'll build it in a general-purpose register then broadcast.
    # But easier: use vpshufb with a 16-byte table in ymm register.
    # Since we only have 16-byte lanes for vpshufb (even in AVX2), we need a 16-byte table.
    # We'll keep the table in ymm8 (both lanes same).

    # Build the 16-byte table in xmm8, then broadcast to ymm8.
    # Table for low nibble and high nibble? Actually vpshufb uses byte indices 0..15.
    # We need a 16-entry table for 0..15? No, vpshufb takes each byte of the source as index into the shuffle mask.
    # Wait: The standard popcnt via vpshufb uses a 16-byte lookup table for 4-bit nibbles.
    # Each byte of input is split into two nibbles, each nibble used to index into a 16-entry table.
    # But we can also use a 256-byte table with vpshufb? No, vpshufb only indexes 0..15.
    # So we use the nibble method: look up popcnt for low 4 bits and high 4 bits separately.

    # Standard approach:
    #   vmovdqu .Ltable(%rip), %xmm8       # 16-byte table: popcnt of 0..15
    #   vbroadcasti128 %xmm8, %ymm8        # duplicate to both lanes

    # However, we can also use the built-in vpopcntd/q if available? Not allowed (AVX-512).
    # So we use the nibble lookup with vpshufb.

    # Let's load the table.
    vmovdqa .Lpopcnt_table(%rip), %xmm8
    vbroadcasti128 %xmm8, %ymm8

    # We'll process 32 elements per iteration (4 ymm registers = 4*4=16 qwords? Wait: ymm holds 4 qwords (256 bits).
    # Actually ymm = 256 bits = 4 x 64-bit elements.
    # We want to compute popcount for 4 qwords at a time.
    # But we need to output 4 longs (64-bit each). We can compute popcount per byte, sum per qword.

    # Better: Process 4 qwords per ymm register. Use 4 ymm registers to process 16 qwords per loop.
    # But we have to do horizontal sum per qword. Let's do 4 qwords per iteration (one ymm) and loop.
    # However, we can do 4 ymm loads (16 qwords) and interleave to hide latency.

    # Let's do a loop that processes 16 qwords per iteration (4 ymm vectors).
    # We'll use ymm0-ymm3 for data, ymm4-ymm7 for temporaries.

    # Constants: mask for low nibble = 0x0F
    vmovdqa .Lmask_low(%rip), %ymm9   # 0x0F repeated

.Lloop16:
    cmpq    $16, %rdi
    jl      .Lloop4

    # Load 4 ymm vectors (16 qwords)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1
    vmovdqu 64(%rsi), %ymm2
    vmovdqu 96(%rsi), %ymm3

    # Process each ymm: compute popcount per qword.
    # We'll write a macro-like sequence for one ymm register.
    # Input in ymmX, output popcount per qword in lower 64 bits of xmm registers? Actually we need 4 separate 64-bit counts.
    # We can compute popcount per byte, then sum per qword using vpaddq.

    # For each ymm:
    #   ymm = data
    #   ymm4 = ymm & 0x0F (low nibbles)
    #   ymm5 = ymm >> 4 & 0x0F (high nibbles)
    #   ymm4 = vpshufb(ymm8, ymm4)  # popcnt low nibble
    #   ymm5 = vpshufb(ymm8, ymm5)  # popcnt high nibble
    #   ymm4 = ymm4 + ymm5          # popcnt per byte
    #   Now we have popcnt per byte in ymm4. Need to sum per qword (8 bytes).
    #   Use vpsadbw against zero to get sum of 8 bytes per 64-bit lane? vpsadbw computes sum of absolute differences of bytes, but if second operand is zero, it's sum of bytes per 64-bit lane.
    #   Actually vpsadbw with zero gives two 64-bit sums per 128-bit lane (sum of 8 bytes each). In AVX2, vpsadbw operates on 128-bit lanes independently.
    #   So we can do vpsadbw %ymm4, %ymm4, %ymm4? Wait, vpsadbw needs two sources. We can do vpxor %ymm5, %ymm5, %ymm5 (zero), then vpsadbw %ymm5, %ymm4, %ymm4.
    #   That yields 4 qword sums (two per 128-bit lane). Perfect.

    # Let's do it for ymm0 -> result in ymm0 (lower 64 bits of each 128-bit lane).
    # We'll use ymm4, ymm5 as temporaries.

    # Process ymm0
    vmovdqa %ymm0, %ymm4
    vpand   %ymm9, %ymm4, %ymm4           # low nibbles
    vpsrlq  $4, %ymm0, %ymm5
    vpand   %ymm9, %ymm5, %ymm5           # high nibbles
    vpshufb %ymm8, %ymm4, %ymm4           # popcnt low
    vpshufb %ymm8, %ymm5, %ymm5           # popcnt high
    vpaddb  %ymm5, %ymm4, %ymm4           # popcnt per byte
    vpxor   %ymm5, %ymm5, %ymm5           # zero
    vpsadbw %ymm5, %ymm4, %ymm0           # sum bytes per qword -> ymm0 now has 4 qword counts

    # Process ymm1
    vmovdqa %ymm1, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm1, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm1

    # Process ymm2
    vmovdqa %ymm2, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm2, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm2

    # Process ymm3
    vmovdqa %ymm3, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm3, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm3

    # Now ymm0, ymm1, ymm2, ymm3 each contain 4 qword popcounts (in the two 64-bit results per 128-bit lane).
    # We need to store them to memory (counts). Each ymm holds 4 counts, but they are in 64-bit lanes at positions 0 and 2 of each 128-bit lane? Actually vpsadbw produces two 64-bit results per 128-bit lane: at byte offset 0 and 8. So in ymm (256-bit), we have 4 results at 64-bit lanes 0,1,2,3? Wait: ymm is two 128-bit lanes. Each lane produces two 64-bit sums at offsets 0 and 8 within the lane. So overall 64-bit lanes: lane0 (bytes 0-7), lane1 (bytes 8-15), lane2 (bytes 16-23), lane3 (bytes 24-31). So yes, four 64-bit results contiguous in the ymm register? Actually they are at 64-bit granularity: the first 64-bit result is at bits 0-63, second at 64-127, third at 128-191, fourth at 192-255. So we can store the whole ymm as 4 qwords? But the results are 64-bit each, so storing 256 bits writes 4 qwords. Perfect.

    # However, the upper 64 bits of each 128-bit lane (the second result) are at offset 8 within the lane, which corresponds to the second qword in the lane. So the four results are exactly the four qwords of the ymm register. So we can just vmovdqu the ymm to memory.

    # Store results
    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    # Advance pointers
    addq    $128, %rsi   # 16 * 8 = 128 bytes
    addq    $128, %rdx
    subq    $16, %rdi
    jmp     .Lloop16

.Lloop4:
    # Process 4 qwords at a time (one ymm)
    cmpq    $4, %rdi
    jl      .Lloop1

    vmovdqu (%rsi), %ymm0
    # Process ymm0
    vmovdqa %ymm0, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm0, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm0
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lloop4

.Lloop1:
    # Process remaining 1-3 qwords using scalar popcnt (hardware instruction)
    # We can use the scalar popcnt instruction (available in SSE4.2, but we assume it's there).
    # However, the problem says we may use SSE2, AVX, AVX2. popcnt is a separate extension (POPCNT).
    # To be safe, we should not rely on scalar popcnt. We'll use the same vector method but with xmm.
    # Since n is small, we can just use the same nibble lookup with xmm registers.

    # We'll process one qword at a time using xmm registers.
    # Load qword into xmm0 (lower 64 bits), zero upper.
    # Use xmm4, xmm5 as temps.

    # We have the table in xmm8 (low 128 bits of ymm8). And mask in xmm9.
    vmovdqa %xmm8, %xmm10   # keep table in xmm10? Actually we can use xmm8 directly.
    vmovdqa %xmm9, %xmm11   # mask

    # Loop for remaining
.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load one qword
    movq    (%rsi), %rax
    vmovq   %rax, %xmm0
    # Process low nibble
    vmovdqa %xmm0, %xmm4
    vpand   %xmm11, %xmm4, %xmm4
    vpsrlq  $4, %xmm0, %xmm5
    vpand   %xmm11, %xmm5, %xmm5
    vpshufb %xmm10, %xmm4, %xmm4
    vpshufb %xmm10, %xmm5, %xmm5
    vpaddb  %xmm5, %xmm4, %xmm4
    vpxor   %xmm5, %xmm5, %xmm5
    vpsadbw %xmm5, %xmm4, %xmm0
    # Result in low 64 bits of xmm0
    vmovq   %xmm0, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.section .rodata
.align 32
.Lpopcnt_table:
    # 16-byte table: popcount of 0..15
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask_low:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
