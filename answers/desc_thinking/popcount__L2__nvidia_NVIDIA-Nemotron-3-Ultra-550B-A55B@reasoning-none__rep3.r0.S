.globl popcount
.type popcount, @function

popcount:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx        # %rbx = n
    movq %rsi, %r12        # %r12 = a
    movq %rdx, %r13        # %r13 = counts

    testq %rbx, %rbx
    jle .Ldone             # if n <= 0, exit (problem says n >= 1, but good practice)

    # --- VEX constants in .rodata (loaded via RIP-relative addressing) ---
    # We use vmovdqa to load these into YMM registers.
    # The addresses are resolved by the linker/loader.
    # Mask for low 4 bits of each byte: 0x0F
    vpcmpeqb %ymm14, %ymm14, %ymm14   # Generate all-ones
    vpand %ymm15, %ymm14, %ymm15      # Clear %ymm15 (dummy)
    # Actually, better to load from memory to avoid long immediate sequences in code.
    # But since we can't easily define .rodata in a single function block without sections,
    # we construct constants in registers.
    # Construct 0x0F byte mask in %ymm14
    vpxor %ymm14, %ymm14, %ymm14
    vpaddb %ymm14, %ymm14, %ymm14     # Still zero
    # Use vpcmpeqb on zero to get 0xFF, then shift/and? No.
    # Standard trick: vpcmpeqb ymm, ymm, ymm -> 0xFF. vpsrlb $4 -> 0x0F.
    vpcmpeqb %ymm14, %ymm14, %ymm14   # %ymm14 = 0xFF...
    vpsrlb $4, %ymm14, %ymm14         # %ymm14 = 0x0F... (Low nibble mask)

    # Lookup table for popcount of 4-bit values (0..15).
    # Values: 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    # We need this in a YMM register for vpshufb.
    # Construct it in %ymm15.
    # Since vpshufb only uses low 4 bits of each byte, we can pack the 16 values into 16 bytes.
    # We can load from stack or construct.
    # Constructing 16 bytes in GP reg then vmovd -> vbroadcast is slow.
    # Best: Store constant in .rodata. Since this is a single .S file, we can emit .section .rodata.
    # However, the prompt asks for "complete .S file in a single asm code block".
    # I will define the constants in .rodata section within the asm block.

    # Wait, RIP-relative addressing requires labels.
    # I will define the constants at the end of the function or in a data section.
    # Let's use .section .rodata .Lconstants.
    # But jumping sections inside a function is messy in inline asm block.
    # Alternative: Construct constants using instructions.
    # popcount_4bit = [0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4]
    # We can build this in %ymm15 using a few instructions.
    # 0x04030302030202010302020102010100 (Little Endian byte order for 16 bytes)
    # Actually vpshufb treats the register as 16 bytes (for 128-bit lanes) or 32 bytes.
    # We need the table in each 128-bit lane.
    # Table bytes (index 0 to 15):
    # 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    # Hex: 00 01 01 02 01 02 02 03 01 02 02 03 02 03 03 04
    # Qwords:
    # 0x0302020103020201
    # 0x0403030203020201
    # We can load this via stack.

    subq $32, %rsp
    movq $0x0302020103020201, (%rsp)
    movq $0x0403030203020201, 8(%rsp)
    movq $0x0302020103020201, 16(%rsp)
    movq $0x0403030203020201, 24(%rsp)
    vmovdqu (%rsp), %ymm15      # %ymm15 = popcount lookup table for 4-bit nibbles
    addq $32, %rsp

    # Zero accumulators
    vpxor %ymm0, %ymm0, %ymm0   # Sum for a[0..3]
    vpxor %ymm1, %ymm1, %ymm1   # Sum for a[4..7]
    vpxor %ymm2, %ymm2, %ymm2   # Sum for a[8..11]
    vpxor %ymm3, %ymm3, %ymm3   # Sum for a[12..15]

    movq %rbx, %r14            # %r14 = n
    shrq $4, %r14              # n / 16
    je .Ltail_vector           # If n < 16, skip main vector loop

.Lloop_16:
    # Load 16 elements (4 YMM registers)
    # a is unsigned long* (8 bytes each). 16 elements = 128 bytes = 4 YMM.
    vmovdqu (%r12), %ymm4
    vmovdqu 32(%r12), %ymm5
    vmovdqu 64(%r12), %ymm6
    vmovdqu 96(%r12), %ymm7

    # Compute popcount for 4 YMM registers (ymm4-7) -> results in ymm4-7
    # Uses %ymm14 (mask 0x0F), %ymm15 (lut)
    # Clobbers %ymm8, %ymm9, %ymm10, %ymm11, %ymm12, %ymm13

    # Process ymm4
    vmovdqa %ymm4, %ymm8
    vpsrlq $4, %ymm8, %ymm8
    vpand %ymm14, %ymm4, %ymm4
    vpand %ymm14, %ymm8, %ymm8
    vpshufb %ymm15, %ymm4, %ymm4
    vpshufb %ymm15, %ymm8, %ymm8
    vpaddb %ymm8, %ymm4, %ymm4
    vpsadbw %ymm15, %ymm4, %ymm4  # Use ymm15 as zero? No, vpsadbw needs zero.
    # vpsadbw sums bytes into 64-bit chunks.
    # We need a zero register for vpsadbw.
    vpxor %ymm8, %ymm8, %ymm8
    vpsadbw %ymm8, %ymm4, %ymm4   # %ymm4 = 4 x 64-bit popcounts
    vpaddq %ymm4, %ymm0, %ymm0

    # Process ymm5
    vmovdqa %ymm5, %ymm8
    vpsrlq $4, %ymm8, %ymm8
    vpand %ymm14, %ymm5, %ymm5
    vpand %ymm14, %ymm8, %ymm8
    vpshufb %ymm15, %ymm5, %ymm5
    vpshufb %ymm15, %ymm8, %ymm8
    vpaddb %ymm8, %ymm5, %ymm5
    vpsadbw %ymm8, %ymm5, %ymm5   # %ymm8 is zero
    vpaddq %ymm5, %ymm1, %ymm1

    # Process ymm6
    vmovdqa %ymm6, %ymm8
    vpsrlq $4, %ymm8, %ymm8
    vpand %ymm14, %ymm6, %ymm6
    vpand %ymm14, %ymm8, %ymm8
    vpshufb %ymm15, %ymm6, %ymm6
    vpshufb %ymm15, %ymm8, %ymm8
    vpaddb %ymm8, %ymm6, %ymm6
    vpsadbw %ymm8, %ymm6, %ymm6
    vpaddq %ymm6, %ymm2, %ymm2

    # Process ymm7
    vmovdqa %ymm7, %ymm8
    vpsrlq $4, %ymm8, %ymm8
    vpand %ymm14, %ymm7, %ymm7
    vpand %ymm14, %ymm8, %ymm8
    vpshufb %ymm15, %ymm7, %ymm7
    vpshufb %ymm15, %ymm8, %ymm8
    vpaddb %ymm8, %ymm7, %ymm7
    vpsadbw %ymm8, %ymm7, %ymm7
    vpaddq %ymm7, %ymm3, %ymm3

    addq $128, %r12
    decq %r14
    jne .Lloop_16

.Ltail_vector:
    # Remaining elements: n % 16
    movq %rbx, %r14
    andq $15, %r14
    je .Lstore_results

    # Process remaining 1-15 elements using scalar popcnt
    # We have 4 accumulators in ymm0-ymm3 (each 4x64bit).
    # We need to extract them to memory or GP regs.
    # Store accumulators to stack.
    subq $128, %rsp
    vmovdqu %ymm0, (%rsp)
    vmovdqu %ymm1, 32(%rsp)
    vmovdqu %ymm2, 64(%rsp)
    vmovdqu %ymm3, 96(%rsp)

    movq %r13, %r15        # %r15 = counts base
    movq %r12, %r11        # %r11 = a base (current)
    xorq %r10, %r10        # index i

.Lscalar_loop:
    movq (%r11), %rax
    popcnt %rax, %rax
    addq %rax, (%r15, %r10, 8)
    addq $8, %r11
    incq %r10
    decq %r14
    jne .Lscalar_loop

    # Add scalar results to vector accumulators on stack
    # We have 16 slots on stack.
    movq %r13, %r11
    xorq %r10, %r10
    movq %rbx, %r14
    andq $~15, %r14        # Round down n to multiple of 16
    # Wait, the scalar loop processed the *last* elements.
    # The vector accumulators correspond to the *first* (n & ~15) elements.
    # The scalar loop processed elements [n&~15 .. n-1].
    # The counts array for these elements was updated directly in memory (%r15 + offset).
    # But the vector accumulators (on stack) hold sums for indices 0..15, 16..31, etc.
    # We must write vector accumulators to counts[0..n&~15-1].
    # Then the scalar part is already done in memory.
    # Wait, counts is output only.
    # Vector loop accumulated into ymm0-3 (sums for 16 elements per iteration).
    # If n=17: Vector loop runs once (16 elements) -> ymm0-3 hold sums for idx 0-15.
    # Tail scalar processes idx 16.
    # We need to store ymm0-3 to counts[0..15].
    # Then scalar stores to counts[16].
    # So we should store vector results first.

    # Actually, in .Lscalar_loop above I added to (%r15, %r10, 8) where %r10 starts at 0.
    # That corresponds to counts[0], counts[1]...
    # But vector loop processed first chunks.
    # Let's fix logic:
    # Vector loop processes chunks of 16.
    # Tail processes remainder.
    # We should store vector accumulators to counts[0 .. k*16-1].
    # Then process tail starting at k*16.

    # Re-evaluating register state at .Ltail_vector:
    # %r12 = a + k*128 (next unprocessed)
    # %r13 = counts
    # %rbx = n
    # %r14 = n % 16
    # ymm0-3 = accumulators for the *last* vector iteration? No, accumulated sum over ALL vector iterations.
    # Yes, ymm0 accumulates sum of popcounts for indices 0, 16, 32...? NO.
    # Look at loop:
    # Iteration 1: loads a[0..15]. ymm0 gets popcount(a[0..3]), ymm1 gets a[4..7], ymm2 a[8..11], ymm3 a[12..15].
    # Iteration 2: loads a[16..31]. ymm0 adds popcount(a[16..19]).
    # So ymm0 holds sums for indices 0,4,8,12, 16,20,24,28... (stride 4, grouped by 4).
    # This is a transposed layout!
    # ymm0: indices 0, 4, 8, 12 (lanes 0,1,2,3 of 64-bit qwords)
    # ymm1: indices 1, 5, 9, 13
    # ymm2: indices 2, 6, 10, 14
    # ymm3: indices 3, 7, 11, 15
    # Next iteration adds 16,20,24,28 to ymm0 lanes.
    # So after loop, ymm0 contains 4 sums: sum(idx 0,16,32...), sum(idx 4,20,36...), sum(idx 8,24...), sum(idx 12,28...).
    # We need to transpose/store this to linear memory counts[0], counts[1]...

    # This transpose is annoying.
    # Better approach: Accumulate in scalar registers or use a different vector strategy.
    # Strategy: Process 4 elements at a time (1 YMM = 4 x 64-bit).
    # Load 4 elements -> compute 4 popcounts -> add to 4 accumulators (GP registers or XMM).
    # Since we have 16 GP registers, we can keep 16 accumulators in GP registers!
    # Loop unroll 16: 16 accumulators in %r8..%r15 (callee saved? No, caller saved: r8-r15).
    # We saved rbx, r12, r13, r14, r15. r8-r11 are free. r12-r15 saved.
    # We can use r8-r11 (4 regs) + maybe stack for more.
    # Or just use XMM registers for horizontal adds at the end.

    # Let's restart the vector logic with a simpler accumulation scheme.
    # Use 4 XMM registers as accumulators (each holds 2x64 or 4x64).
    # Actually, vpopcntd/q is AVX512. We are AVX2.
    # Harley-Seal / PSHUFB is standard.
    # We can process 4 elements per YMM (since 256 bits / 64 bits = 4).
    # Keep 4 accumulators in XMM registers (each 128-bit = 2x64).
    # Loop step 4 elements.
    # This avoids the transpose nightmare.

    # --- REVISED PLAN ---
    # Use 4 XMM registers for accumulation: xmm0, xmm1, xmm2, xmm3.
    # Each holds 2x u64 counts.
    # Total 8 elements per iteration.
    # Unroll 2x -> 16 elements per loop iteration.
    # Load 2 YMM (a[i..i+7]), compute popcounts -> 2 YMM results (each 4x u64).
    # vpsadbw gives 4x u64 per YMM.
    # Add to xmm accumulators (need to widen to 128-bit add).
    # vpaddq on XMM.

    # Let's rewrite the function from the label .Lvector_main.
    # I'll keep the constant setup.

    jmp .Lvector_main_revised

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# --- Constants in .rodata ---
.section .rodata.cst8, "a", @progbits
.align 32
.Lmask_0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.Llut_nibble:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.text
.align 16
.Lvector_main_revised:
    # Load constants
    vmovdqa .Lmask_0F(%rip), %ymm14
    vmovdqa .Llut_nibble(%rip), %ymm15

    movq %rdi, %rbx        # n
    movq %rsi, %r12        # a
    movq %rdx, %r13        # counts

    # Zero 4 XMM accumulators (each holds 2x u64 = 128 bits)
    vpxor %xmm0, %xmm0, %xmm0
    vpxor %xmm1, %xmm1, %xmm1
    vpxor %xmm2, %xmm2, %xmm2
    vpxor %xmm3, %xmm3, %xmm3

    movq %rbx, %r14
    shrq $4, %r14          # n / 16 (since we do 16 per iter: 4 YMM loads? No, 8 elements per YMM popcnt result? Wait.)
    # 1 YMM load = 4 elements (uint64).
    # Popcnt 4 elements -> 4x u64 counts (in YMM lanes via psadbw).
    # We want to do 16 elements per loop -> 4 YMM loads.
    # Accumulators: 4 XMM regs * 2 lanes = 8 u64 slots.
    # 16 elements / 8 slots = 2. We need to accumulate 2 iterations into same slots? No.
    # Better: 4 YMM loads -> 4 results (each 4x u64).
    # Add them to 4 XMM accums (each 2x u64).
    # We have 16 results, 8 slots. Map 16->8 by pairing?
    # Let's just use 8 XMM registers for accumulation? Only 16 XMM regs total.
    # xmm0..xmm7 for accumulators (16 u64 slots). Matches 16 elements.
    # Loop step 16.
    # Load 4 YMM (a0..a15).
    # Compute popcnt -> 4 YMM (each 4x u64).
    # vextracti128 / vmovdqa to move low/high 128 bits of each YMM to XMM accums.
    # vpaddq to accumulate.

    vpxor %xmm4, %xmm4, %xmm4
    vpxor %xmm5, %xmm5, %xmm5
    vpxor %xmm6, %xmm6, %xmm6
    vpxor %xmm7, %xmm7, %xmm7
    vpxor %xmm8, %xmm8, %xmm8
    vpxor %xmm9, %xmm9, %xmm9
    vpxor %xmm10, %xmm10, %xmm10
    vpxor %xmm11, %xmm11, %xmm11
    # xmm0..xmm7 used? Let's use xmm0..xmm7 for accumulators.
    vpxor %xmm0, %xmm0, %xmm0
    vpxor %xmm1, %xmm1, %xmm1
    vpxor %xmm2, %xmm2, %xmm2
    vpxor %xmm3, %xmm3, %xmm3
    vpxor %xmm4, %xmm4, %xmm4
    vpxor %xmm5, %xmm5, %xmm5
    vpxor %xmm6, %xmm6, %xmm6
    vpxor %xmm7, %xmm7, %xmm7
    # That's 8 XMM accumulators = 16 x 64-bit counters.

    testq %r14, %r14
    je .Ltail_main

.Lloop_16_main:
    # Load 16 elements (4 YMM)
    vmovdqu (%r12), %ymm8
    vmovdqu 32(%r12), %ymm9
    vmovdqu 64(%r12), %ymm10
    vmovdqu 96(%r12), %ymm11

    # Popcount 4 YMMs -> results in ymm8..ymm11 (each 4x u64 in 64-bit lanes)
    # Macro: POPCNT_YMM src, dst, tmp1, tmp2
    # src in ymm8, dst in ymm8, tmp1=ymm12, tmp2=ymm13
    # We have ymm12, ymm13, ymm14(mask), ymm15(lut) free.
    # ymm14, ymm15 are constants.
    # Use ymm12, ymm13 as temps.

    # Process ymm8 -> ymm8
    vmovdqa %ymm8, %ymm12
    vpsrlq $4, %ymm12, %ymm12
    vpand %ymm14, %ymm8, %ymm8
    vpand %ymm14, %ymm12, %ymm12
    vpshufb %ymm15, %ymm8, %ymm8
    vpshufb %ymm15, %ymm12, %ymm12
    vpaddb %ymm12, %ymm8, %ymm8
    vpxor %ymm12, %ymm12, %ymm12
    vpsadbw %ymm12, %ymm8, %ymm8   # ymm8 = 4x u64 counts

    # Process ymm9 -> ymm9
    vmovdqa %ymm9, %ymm12
    vpsrlq $4, %ymm12, %ymm12
    vpand %ymm14, %ymm9, %ymm9
    vpand %ymm14, %ymm12, %ymm12
    vpshufb %ymm15, %ymm9, %ymm9
    vpshufb %ymm15, %ymm12, %ymm12
    vpaddb %ymm12, %ymm9, %ymm9
    vpsadbw %ymm12, %ymm9, %ymm9   # ymm12 is zero

    # Process ymm10 -> ymm10
    vmovdqa %ymm10, %ymm12
    vpsrlq $4, %ymm12, %ymm12
    vpand %ymm14, %ymm10, %ymm10
    vpand %ymm14, %ymm12, %ymm12
    vpshufb %ymm15, %ymm10, %ymm10
    vpshufb %ymm15, %ymm12, %ymm12
    vpaddb %ymm12, %ymm10, %ymm10
    vpsadbw %ymm12, %ymm10, %ymm10

    # Process ymm11 -> ymm11
    vmovdqa %ymm11, %ymm12
    vpsrlq $4, %ymm12, %ymm12
    vpand %ymm14, %ymm11, %ymm11
    vpand %ymm14, %ymm12, %ymm12
    vpshufb %ymm15, %ymm11, %ymm11
    vpshufb %ymm15, %ymm12, %ymm12
    vpaddb %ymm12, %ymm11, %ymm11
    vpsadbw %ymm12, %ymm11, %ymm11

    # Accumulate: ymm8..11 each have 4x u64 (low 128: 2x u64, high 128: 2x u64)
    # Accumulators: xmm0..xmm7 (16 slots)
    # ymm8 -> xmm0 (low), xmm1 (high)
    # ymm9 -> xmm2 (low), xmm3 (high)
    # ymm10 -> xmm4 (low), xmm5 (high)
    # ymm11 -> xmm6 (low), xmm7 (high)

    vmovdqa %xmm8, %xmm12        # Low 128 of ymm8
    vextracti128 $1, %ymm8, %xmm13 # High 128 of ymm8
    vpaddq %xmm12, %xmm0, %xmm0
    vpaddq %xmm13, %xmm1, %xmm1

    vmovdqa %xmm9, %xmm12
    vextracti128 $1, %ymm9, %xmm13
    vpaddq %xmm12, %xmm2, %xmm2
    vpaddq %xmm13, %xmm3, %xmm3

    vmovdqa %xmm10, %xmm12
    vextracti128 $1, %ymm10, %xmm13
    vpaddq %xmm12, %xmm4, %xmm4
    vpaddq %xmm13, %xmm5, %xmm5

    vmovdqa %xmm11, %xmm12
    vextracti128 $1, %ymm11, %xmm13
    vpaddq %xmm12, %xmm6, %xmm6
    vpaddq %xmm13, %xmm7, %xmm7

    addq $128, %r12
    decq %r14
    jne .Lloop_16_main

.Ltail_main:
    # Store 8 XMM accumulators (16 u64) to stack
    subq $128, %rsp
    vmovdqu %xmm0, (%rsp)
    vmovdqu %xmm1, 16(%rsp)
    vmovdqu %xmm2, 32(%rsp)
    vmovdqu %xmm3, 48(%rsp)
    vmovdqu %xmm4, 64(%rsp)
    vmovdqu %xmm5, 80(%rsp)
    vmovdqu %xmm6, 96(%rsp)
    vmovdqu %xmm7, 112(%rsp)

    # Remaining elements
    movq %rbx, %r14
    andq $15, %r14
    je .Lfinal_store

    # Process tail scalar
    movq %r12, %r11       # a + offset
    movq %rsp, %r10       # stack base (counts for first 16*k elements)
    # We need to add tail elements to counts array.
    # The vector accumulators on stack correspond to indices [0..16*k-1].
    # The tail elements are indices [16*k .. n-1].
    # We should write vector results to memory (counts), then scalar write tail.
    # Or accumulate scalar into stack slots 16*k .. 16*k+15, then write all.
    # Stack has 16 slots. k = n/16. Tail starts at 16*k.
    # If we use stack slots 0..15 for vector accumulators (indices 0..15, 16..31... summed),
    # we cannot use them for tail indices unless k=0.
    # So: Write vector accumulators to counts[0..16*k-1] FIRST.
    # Then process tail writing directly to counts[16*k..n-1].

    # Write vector results to counts
    movq %r13, %rdi       # counts base
    movq %rbx, %rsi
    shrq $4, %rsi         # k = n/16
    testq %rsi, %rsi
    je .Lno_vector_store

    movq %rsp, %rsi       # stack src
    movq %r13, %rdi       # counts dst
    movq $8, %rcx         # 8 xmm registers = 128 bytes per k? No.
    # Each iteration of vector loop produced 16 counts added to 16 stack slots.
    # Stack slots hold TOTAL sum for each of the 16 positions modulo 16.
    # Wait. My accumulation logic:
    # xmm0 accumulates indices 0, 16, 32, ...
    # xmm1 accumulates indices 1, 17, 33, ...
    # ...
    # xmm7 accumulates indices 7, 23, 39 ...? No.
    # ymm8 (elements 0,1,2,3) -> xmm0 (0,1), xmm1 (2,3)
    # ymm9 (4,5,6,7) -> xmm2 (4,5), xmm3 (6,7)
    # ymm10 (8,9,10,11) -> xmm4 (8,9), xmm5 (10,11)
    # ymm11 (12,13,14,15) -> xmm6 (12,13), xmm7 (14,15)
    # Next iteration:
    # ymm8 (16,17,18,19) -> added to xmm0 (16,17), xmm1 (18,19).
    # So xmm0 holds sum(idx 0,16,32...) and sum(idx 1,17,33...).
    # This is STRIDED accumulation.
    # We need to write out: counts[0] = xmm0[0], counts[1] = xmm0[1], counts[16] = xmm0[0] (next iter)? NO.
    # xmm0[0] = sum of idx 0, 16, 32...
    # xmm0[1] = sum of idx 1, 17, 33...
    # This is completely wrong for linear output. We need counts[i] = popcount(a[i]).
    # The vector loop computes popcount for each element correctly, but accumulates them strided.
    # We cannot easily "untranspose" 16 strided streams without another loop.

    # ABORT STRIDED ACCUMULATION.
    # We must accumulate linearly.
    # Option: Don't accumulate across iterations. Store results of each iteration immediately.
    # Loop body: Load 16 -> Popcnt 16 -> Store 16.
    # This is memory bound but correct and simple.
    # Bandwidth: Load 128B, Store 128B per 16 elements. L1 cache can handle ~64B/cycle.
    # 16 elements = 128B load + 128B store = 256B. 4 cycles/iter ideal. Popcnt ~10 cycles.
    # Compute bound likely.
    # But storing 16 u64 (128B) requires 2x vmovdqu (YMM) or 4x vmovdqu (XMM).
    # We have results in ymm8..11 (4 YMM regs, each 4x u64).
    # We can store them directly to memory.
    # counts + offset.
    # This avoids accumulators and transpose entirely.

    # RESTART: Simple Loop - Load, Popcnt, Store.
    # No accumulators needed.
    # Registers: ymm0-3 for data, ymm4-7 for temps, ymm14/15 constants.
    # Loop 16 elements (4 YMM).
    # This is much better.

    jmp .Lsimple_vector_loop

.Lno_vector_store:
    # k=0, no vector iterations ran. Stack is zero.
    # Fall through to tail.
    jmp .Ltail_scalar_only

.Lsimple_vector_loop:
    # Constants already in ymm14, ymm15
    movq %rdi, %rbx        # n
    movq %rsi, %r12        # a
    movq %rdx, %r13        # counts

    movq %rbx, %r14
    shrq $4, %r14          # n / 16
    je .Ltail_scalar_only

.Lvec_loop:
    # Load 16 elements (4 YMM)
    vmovdqu (%r12), %ymm0
    vmovdqu 32(%r12), %ymm1
    vmovdqu 64(%r12), %ymm2
    vmovdqu 96(%r12), %ymm3

    # Popcount ymm0 -> ymm0
    vmovdqa %ymm0, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm0, %ymm0
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm0, %ymm0
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm0, %ymm0
    vpxor %ymm4, %ymm4, %ymm4
    vpsadbw %ymm4, %ymm0, %ymm0  # ymm0 = 4x u64

    # Popcount ymm1 -> ymm1
    vmovdqa %ymm1, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm1, %ymm1
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm1, %ymm1
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm1, %ymm1
    vpsadbw %ymm4, %ymm1, %ymm1

    # Popcount ymm2 -> ymm2
    vmovdqa %ymm2, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm2, %ymm2
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm2, %ymm2
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm2, %ymm2
    vpsadbw %ymm4, %ymm2, %ymm2

    # Popcount ymm3 -> ymm3
    vmovdqa %ymm3, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm3, %ymm3
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm3, %ymm3
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm3, %ymm3
    vpsadbw %ymm4, %ymm3, %ymm3

    # Store 16 counts (4 YMM) to counts
    vmovdqu %ymm0, (%r13)
    vmovdqu %ymm1, 32(%r13)
    vmovdqu %ymm2, 64(%r13)
    vmovdqu %ymm3, 96(%r13)

    addq $128, %r12
    addq $128, %r13
    decq %r14
    jne .Lvec_loop

.Ltail_scalar_only:
    # Remaining 0-15 elements
    movq %rbx, %r14
    andq $15, %r14
    je .Ldone_cleanup

    movq %r12, %rsi       # a + offset
    movq %r13, %rdi       # counts + offset
    xorq %rax, %rax

.Lscalar_tail:
    movq (%rsi), %rax
    popcnt %rax, %rax
    movq %rax, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r14
    jne .Lscalar_tail

.Ldone_cleanup:
    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# Note: The .rodata section was defined earlier in the stream.
# The assembler will handle multiple .section directives.
# The function starts at 'popcount:' label.
# I need to make sure the first 'popcount:' label is the entry.
# The code above has 'popcount:' then jumps to .Lvector_main_revised then .Lsimple_vector_loop.
# I should remove the dead code paths and just have the clean implementation.
# The final output should be a single cohesive .S file.
# I will structure it cleanly in the final block.

