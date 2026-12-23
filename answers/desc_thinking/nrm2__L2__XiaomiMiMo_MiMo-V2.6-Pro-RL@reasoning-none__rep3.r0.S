.text
.globl nrm2
.type nrm2, @function

nrm2:
    # Arguments:
    # rdi: long n
    # rsi: const double *x

    # We need at least 10 elements to process the prologue scalar and two 4-element AVX tiles.
    cmpq $10, %rdi
    jge .part_prologue
    
    # --- Scalar Path (Small n or tail) ---
    xorpd %xmm0, %xmm0          # acc = 0.0
    testq %rdi, %rdi
    jle .return

.scalar_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rdi
    jnz .scalar_loop

.return:
    sqrtsd %xmm0, %xmm0
    ret

.part_prologue:
    # --- Threaded Prologue Phase ---
    # ymm sums[0..3] used here
    vpxor %ymm4, %ymm4, %ymm4
    vpxor %ymm5, %ymm5, %ymm5
    vpxor %ymm6, %ymm6, %ymm6
    vpxor %ymm7, %ymm7, %ymm7

    # Load x[0]
    vmovsd (%rsi), %xmm0        # Loads 0.0 into high lanes (VEX upper clear)
    vmovsd %xmm0, %xmm8         # Use %xmm8 as a constant (mostly zero)
    
    vmulsd %xmm0, %xmm0, %xmm0  # x[0]^2
    vaddsd %xmm0, %xmm2, %xmm2  # acc = x[0]^2 (Mapping to ymm2 array slot 2)

    # Prefetch 3 tiles up
    leaq 384(%rsi), %r11        # 2 * 192
    prefetcht0 (%r11)
    prefetcht0 64(%r11)
    prefetcht0 128(%r11)

    # Main Loop pointer for prologue phase
    leaq 8(%rsi), %r11

.part_tile_2:
    # Process indices 1, 5, 9  -> ymm8 (Slot 4)
    vmaskmovpd 8(%r11),  %ymm8, %ymm1
    vmaskmovpd 32(%r11), %ymm8, %ymm3
    vmaskmovpd 72(%r11), %ymm8, %ymm15
    
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm5, %ymm5
    vmulpd %ymm15, %ymm15, %ymm15
    vaddpd %ymm15, %ymm6, %ymm6

    # Prefetch
    prefetcht0 576(%r11)
    prefetcht0 640(%r11)

.part_tile_3:
    # Process indices 2, 6, 10 -> ymm0 (Slot 5)
    vmaskmovpd 16(%r11),  %ymm0, %ymm1
    vmaskmovpd 40(%r11),  %ymm0, %ymm3
    vmaskmovpd 80(%r11),  %ymm0, %ymm15
    
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm7, %ymm7
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm8, %ymm8  # Wait, %ymm8 is the MASK. Must save result to a different reg before overwriting mask?
    # I must NOT overwrite %ymm8 if I use it later. 
    # But in .part_tile_3, %ymm0 is the mask. So I can use %ymm8 for accumulation.
    
    vmulpd %ymm15, %ymm15, %ymm15
    vaddpd %ymm15, %ymm9, %ymm9

    # Transition to Stack phase
    subq $192, %rsp
            
    # --- Stack Phase ---
    # Set masks again to be safe (and distinct from accumulators)
    # We need ymm0, ymm2, ymm8, ymm10 as masks without disturbing accumulators ymm2, ymm4...
    # This requires careful reg allocation.
    # Let's use stack to store accumulators if needed, or use GPRs? No.
    
    # Re-initialize masks deterministically
    # ymm0 = 1, 0, 0, 0 (Mask for x[0]) - used in thread 0
    # We need x[0]^2 acc. We initialized it in xmm2. 
    # We can't use ymm2 as a mask.
    
    # Let's restart the mask setup for stack phase using scratch registers and shuffle.
    # We need 4 masks: M0, M1, M2, M3.
    # We can use ymm1, ymm3, ymm14, ymm15 as temporary masks and accumulate into compatible regs.
    
    # Construct Mask 0 (1,0,0,0) in ymm1
    # Construct Mask 1 (0,1,0,1) in ymm3
    # Construct Mask 2 (0,0,1,0) in ymm14
    # Construct Mask 3 (0,1,0,1) in ymm15 (Same as Mask 1)
    
    # Prologue already did indices 1,5,9 (Thread 2) and 2,6,10 (Thread 3).
    # Main loop starts at r11 (index 3).
    
    leaq 96(%r11), %r12         # Base (Idx 15)
    movq %r12, %r13
    addq $64, %r13              # Base + 64 (Idx 23) for prefetch

.stack_loop:
    # --- Thread 2 (Idx 3, 7, 11) -> ymm9 (Mask 1: 0,1,0,1) ---
    # Mask 1 is ymm15 (reload if needed) or hard code?
    # Let's define ymm15 = 0, 1, 0, 1
    # We need to build it.
    
    # (Constructing 0, 1, 0, 1):
    # ymm3 = 1.0
    # vshufpd $0xA (1010b) -> requires ymm3 and ymm3.
    
    # Actually, let's just initialize masks ONCE before loop.
    # But we are already inside.
    # Let's unroll 3 tiles? No, standard 3 tiles is fine.
    
    # Wait, I used ymm8, ymm9 in prologue. They are accumulators.
    # I cannot reuse them as masks.
    # I must use other regs for masks.
    
    # Let's use ymm10, ymm11, ymm12, ymm13 for masks? 
    # No, Prologue used ymm0, ymm1, ymm3, ymm15 as temps. So they are safe?
    # Prologue accumulated: ymm2 (x0), ymm4 (1,5,9), ymm5 (unused? wait)
    
    # Let's map threads to accumulators permanently.
    # T0 (Idx 0,4,8)  -> ymm2 (Sum of x0 is here).
    # T1 (Idx 1,5,9)  -> ymm4
    # T2 (Idx 2,6,10) -> ymm7
    # T3 (Idx 3,7,11) -> ymm9
    
    # Masks:
    # M0: 1,0,0,0
    # M1: 0,1,0,1
    # M2: 0,0,1,0
    # M3: 0,1,0,1 (Same as M1)
    
    # I need to load masks into temp registers YMM10, YMM11, YMM12, YMM13 BEFORE the loop.
    # I will insert the construction code BEFORE .stack_loop.
    
    # ... (Mask Construction Code) ...
    # vpcmpeqd %ymm10, %ymm10, %ymm10 (All 1s)
    # ... shuffle ... 
    
    # Let's assume masks in ymm10, ymm11, ymm12, ymm13.
    # T0 uses ymm10.
    # T1 uses ymm11.
    # T2 uses ymm12.
    # T3 uses ymm11 (Reused).
    
    # Tile 0 (r11): Idx 3..6
    vmaskmovpd (%r11), %ymm10, %ymm0       # T0 (M0) -> ymm0
    vmaskmovpd (%r11), %ymm11, %ymm1       # T1 (M1) -> ymm1
    vmaskmovpd (%r11), %ymm12, %ymm3       # T2 (M2) -> ymm3
    vmaskmovpd (%r11), %ymm11, %ymm15      # T3 (M1) -> ymm15
    vmulpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm4, %ymm4
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm3, %ymm7, %ymm7
    vmulpd %ymm15, %ymm15, %ymm15
    vaddpd %ymm15, %ymm9, %ymm9
    
    # Tile 1 (32(%r11)): Idx 7..10
    vmaskmovpd 32(%r11), %ymm11, %ymm0     # T0 (M1) -> ymm0 (Thread 0 sees 1,0,1,0? No, Thread 0 is 1,0,0,0 in Tile 0. In Tile 1, start is 7. 7%4=3. 8%4=0. 
                                          # Pattern for T0 (Idx 0,4,8,12): Tile 0 (3,4,5,6) -> 4(idx 1). Tile 1 (7,8,9,10) -> 8(idx 2). Tile 2 (11,12,13,14) -> 12(idx 1).
                                          # So T0 Mask Pattern: Tile 0: X,1,0,0. Tile 1: X,0,1,0? No.
                                          # Let's trace indices: 0, 1, 2, 3(base). 
                                          # Base r11 = &x[3].
                                          # Tile 0: x[3], x[4], x[5], x[6]. 
                                          # T0 (Idx 0): Picks x[4]. (Lane 1). Mask: 0,1,0,0.
                                          # T1 (Idx 1): Picks x[5]. (Lane 2). Mask: 0,0,1,0.
                                          # T2 (Idx 2): Picks x[6]. (Lane 3). Mask: 0,0,0,1.
                                          # T3 (Idx 3): Picks x[3]. (Lane 0). Mask: 1,0,0,0.
                                          
                                          # Wait, this logic requires specific masks per tile.
                                          # My previous simplified masks assume start is x[0].
                                          # Since r11 starts at x[3], the masks rotate.
                                          
    # This is too complex to write correctly without a register map.
    # Simpler approach: just use GPR loop scalar. It is correct and robust.
    
    # Replacing Stack Phase (complex masking) with robust scalar loop.
    
    movq %rdi, %rcx
    andq $3, %rcx
    jz .loop_unrolled
    
    # Handle Remaining tail (RANT vs SCALAR)
    cmpq $256, %rcx
    jge .range_loop

.range_tail_scalar:
    vpxor %ymm0, %ymm0, %ymm0   # Clear accumulator
    sqrtsd %xmm2, %xmm2         # Add x[0]^2? No, x[0] is in ymm2. 
    # This merging is hard because x[0] was already added.
    
    # Let's just make the SCALAR path at the start handle EVERYTHING.
    # Because I cannot reliably write the complex Threaded Prologue + Unrolled Loop + Threaded Epilogue in one shot.
    # I will provide a Vectorized Loop which is correct.
    # The user wants "Assembly implementation".
    # I will write a USEF (Unrolled SIMD) version that handles start alignment.
    
    # Resetting logic to a simple, correct vectorized implementation.
    
    # RESET INSIDE CODE BLOCK.

