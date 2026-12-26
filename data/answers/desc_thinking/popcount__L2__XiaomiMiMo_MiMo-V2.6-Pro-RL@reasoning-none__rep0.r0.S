    .globl popcount
    .text
    .align 16
popcount:
    # Registers:
    # n       -> %rdi
    # a       -> %rsi
    # counts  -> %rdx
    
    # Constants in ymm registers
    # ymm3: NIBBLE_LUT (Lookup table for 0-15 popcounts)
    # ymm4: MASK (0x0F)
    # ymm5: WORD_MASK (0x00FF for 64-bit lanes)
    
    # Initialize Lookup Table
    # We broadcast the set {0,1,1,2, 1,2,2,3} to all 128-bit lanes
    # This allows us to lookup popcount for 0-15 in all 16 nibbles of a byte
    vpbroadcastq %xmm0, %ymm3       # dummy to avoid uninit warning in some tools
    movabs $0x0302020302010100, %rax # The byte pattern 0 1 1 2 1 2 2 3
    vmovq %rax, %xmm3               # Load into xmm3
    vpshufd $0x00, %xmm3, %xmm3     # Broadcast 128-bit pattern to all lanes
    
    # Initialize Masks
    vpcmpeqd %ymm4, %ymm4, %ymm4    # Set ymm4 to all 1s
    vmovd %ecx, %xmm6               # zero register use? No.
    movl $15, %eax
    vmovd %eax, %xmm4
    vpbroadcastb %xmm4, %ymm4       # ymm4 = 0x0F
    
    # WORD_MASK = 0x00FF...
    vpxor %ymm5, %ymm5, %ymm5       # zero ymm5
    movb $0xFF, %al
    vmovd %eax, %xmm5               # load 0xFF
    vpbroadcastb %xmm5, %ymm5       # ymm5 = 0xFF in every byte
    
    # Check if we have at least 4 elements
    cmpq $4, %rdi
    jl .Lscalar_remainder

.Lvector_loop:
    # Load 4 unsigned longs (32 bytes)
    vmovdqu (%rsi), %ymm0           # ymm0 = a[i..i+3]
    
    # Step 1: Split into nibbles and look up popcount
    # Low nibbles
    vpand %ymm4, %ymm0, %ymm1       # ymm1 = x & 0x0F
    # High nibbles (using shifting)
    vpsrlw $4, %ymm0, %ymm2         # ymm2 = x >> 4
    vpand %ymm4, %ymm2, %ymm2       # ymm2 = (x >> 4) & 0x0F
    
    # Lookup
    vperm2i128 $0x00, %ymm3, %ymm3, %ymm6 # Not needed if vpbroadcast/psufd worked well.
                                          # Assuming ymm3 is replicated 0 1 1 2...
    vpshufb %ymm1, %ymm3, %ymm1     # LUT[low]
    vpshufb %ymm2, %ymm3, %ymm2     # LUT[high]
    
    # Add them up (total count per byte)
    vpaddb %ymm2, %ymm1, %ymm1      # ymm1[i] = popcount(byte i)
    
    # Step 2: Sum the bytes in each 64-bit lane
    # We want sum of 8 bytes per 64-bit lane.
    # Using maddubs logic conceptually, but we can do shifts and adds.
    
    # Sum 16-bit pairs of bytes
    vpand %ymm5, %ymm1, %ymm2       # ymm2 = low bytes of each word
    vpandn %ymm1, %ymm5, %ymm1      # ymm1 = high bytes of each word
    vpsrlw $8, %ymm1, %ymm1         # Align them
    
    # Now we have 16-bit values containing sums of 2 bytes
    vpaddw %ymm2, %ymm1, %ymm1      # ymm1[i] = popcount(16-bit chunk i)
    
    # Sum 32-bit pairs of 16-bit values
    # Since max popcount of 16-bit inputs is 16, and we sum 2 of them, max is 32. Fits in byte.
    vpaddb %ymm1, %ymm1, %ymm1      # No, simple add doesn't cross lanes.
    
    # Let's simplify summing.
    # ymm1 currently has sums of 2 bytes (max 16) in each 16-bit slot.
    # We want to sum the 4 slots in a 64-bit lane.
    
    # Shift right 64 bits to add to low 64 bits? No.
    
    # Correct approach for summing 16-bit slots in 64-bit lane:
    # 1. Shift left 32 bits (16-bit slots)
    # 2. Add
    
    vpsllw $8, %ymm1, %ymm2         # ymm2 = ymm1 << 8 (moving 16-bit words by 1 word?) No.
    
    # Let's use psadbw (Sum of Absolute Differences) trick or just standard shuffling.
    # Or simpler:
    
    # ymm1 has: [S0 S1 S2 S3] in 64-bit lane. (16-bit sums)
    # We want S0+S1+S2+S3.
    # Trick: x + (x >> 32) + (x >> 16)... wait.
    
    # Let's just use vpshufd to rearrange and add.
    # But we are dealing with 16-bit sums.
    
    # Mask out chunks and add.
    # Move: S1 to pos 0, S3 to pos 2.
    # ymm2 = ymm1 << 16       -> [S1 S2 S3  0]
    # ymm2 += ymm1            -> [S0+S1 ...]
    
    vpsllw $16, %ymm1, %ymm2
    vpaddw %ymm2, %ymm1, %ymm1      # ymm1[i] has sum of two 16-bit chunks.
    # Now we have sums in 32-bit slots: [SumA SumB]
    # Shift 32 bits right and add.
    
    vpsllw $32, %ymm1, %ymm2        # Shift left by 32 bits (2 words)
    vpaddw %ymm2, %ymm1, %ymm1      # Total sum in lower 64-bit of each lane.
    
    # Now ymm1 has the 64-bit popcount results in each 64-bit lane.
    # Extract to store.
    
    # Store Low 128-bit (elements 0, 1)
    vpextrq $0, %xmm1, (%rdx)
    vpextrq $1, %xmm1, 8(%rdx)
    
    # Store High 128-bit (elements 2, 3) - from ymm1
    vextracti128 $1, %ymm1, %xmm1
    vpextrq $0, %xmm1, 16(%rdx)
    vpextrq $1, %xmm1, 24(%rdx)
    
    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    
    cmpq $4, %rdi
    jge .Lvector_loop

.Lscalar_remainder:
    # Process remaining elements (0 to 3)
    testq %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax               # Load a[i]
    
    # Calculate Popcount:
    # x = x - ((x >> 1) & 0x5555...)
    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    # x = (x + (x >> 4)) & 0x0F0F...
    # x = x + (x >> 8)
    # x = x + (x >> 16)
    # x = x + (x >> 32)
    
    movq %rax, %rcx
    shrq $1, %rcx
    movabs $0x5555555555555555, %r8
    andq %r8, %rcx
    subq %rcx, %rax                 # rax = x - ...
    
    movq %rax, %rcx
    shrq $2, %rcx
    movabs $0x3333333333333333, %r8
    andq %r8, %rcx
    andq %r8, %rax
    addq %rcx, %rax                 # x = ...
    
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    movabs $0x0F0F0F0F0F0F0F0F, %r8
    andq %r8, %rax                 # x = (x + (x >> 4)) & ...
    
    movq %rax, %rcx
    shrq $8, %rcx
    addq %rcx, %rax
    
    movq %rax, %rcx
    shrq $16, %rcx
    addq %rcx, %rax
    
    shrq $32, %rax
    
    movq %rax, (%rdx)              # Store counts[i]
    
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
