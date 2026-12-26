    .text
    .globl popcount
    .type popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts
    # rsi is not callee-saved; we'll just use it as pointer and restore before return? No, rsi is caller-saved, but we are in a function; the caller doesn't care about rsi after return per ABI (caller-saved). However, rsi and rdx are inputs we modify. We don't need to restore them.
    # We need to be careful: rdx is an input (counts). We will modify it. That's fine.
    # We need a counter. Use rcx (caller-saved).
    
    # Save callee-saved registers we use: we don't really need any if we use rcx, rax, rbx for tail, and ymm regs.
    # But we must align stack if we spill. We won't spill.
    # However, we use r12-r15? No.
    # We use rsi and rdx as pointers.
    # We use rcx as counter.
    # We use rax, rbx for scalar tail.
    
    # Compute n_vec = n & ~3
    movq    %rdi, %rcx          # rcx = n
    andq    $~3, %rcx           # rcx = n & ~3 (largest multiple of 4)
    
    # If rcx == 0, skip vector loop
    testq   %rcx, %rcx
    jz      .Ltail              # jump if no vector elements
    
    # Vector loop: process 4 elements at a time
    # rsi = a, rdx = counts
    .Lvec_loop:
        vmovdqu (%rsi), %ymm0   # load 32 bytes = 4 x u64
        
        # Step 1: count2 = x - ((x >> 1) & 0x5555555555555555)
        vpsrlq  $1, %ymm0, %ymm1
        vpand   $0x5555555555555555, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0    # ymm0 = x - ((x>>1)&mask) -> actually x - mask_shifted. Wait, formula is x - ((x>>1)&mask). So ymm0 = x, ymm1 = (x>>1)&mask. vpsubq ymm1, ymm0 gives x - ymm1. Correct.
        
        # Step 2: count4 = (count2 & 0x3333...) + ((count2 >> 2) & 0x3333...)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   $0x3333333333333333, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0    # ymm0 = (count2 & mask3) + ((count2>>2)&mask3). But we need to mask count2 first? The formula is (count2 & mask) + ((count2>>2) & mask). The addition doesn't carry between 4-bit fields because each field is at most 3+3=6 < 15. But we didn't mask count2 before adding. Let's re-check.
        # Actually, the standard algorithm is:
        # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
        # So we need to mask ymm0 before adding. Let's fix.
        # Wait, I overwrote ymm0. Let me redo this step correctly.
        
        # Actually, the previous step gave count2 in ymm0. For step 2, we need:
        # tmp = count2 >> 2 & mask
        # count2 = count2 & mask
        # result = count2 + tmp
        # Let's redo from step 1 properly.
        
        # I'll restart the vector computation in the loop.
        
    # Let me rewrite the vector part correctly.
    
    # I'll restructure the code.
    
popcount:
    movq    %rdi, %rcx
    andq    $~3, %rcx
    
    testq   %rcx, %rcx
    jz      .Ltail
    
    .Lvec_loop:
        vmovdqu (%rsi), %ymm0
        
        # Step 1: x - ((x >> 1) & 0x5555555555555555)
        vpsrlq  $1, %ymm0, %ymm1
        vpand   $0x5555555555555555, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0   # ymm0 = count2
        
        # Step 2: (count2 & 0x3333...) + ((count2 >> 2) & 0x3333...)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   $0x3333333333333333, %ymm1, %ymm1
        vpand   $0x3333333333333333, %ymm0, %ymm0
        vpaddq  %ymm1, %ymm0, %ymm0   # ymm0 = count4
        
        # Step 3: (count4 + (count4 >> 4)) & 0x0F0F0F0F0F0F0F0F
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   $0x0F0F0F0F0F0F0F0F, %ymm0, %ymm0   # ymm0 = four 4-bit popcounts per 64-bit lane
        
        # Step 4: Horizontal sum of the four 4-bit values in each 64-bit lane
        # ymm0 has [d][c][b][a] where each is a 4-bit value in its respective nibble position (0-3, 4-7, 8-11, 12-15 for low 32 bits of each 64-bit lane, and similarly for high 32 bits).
        # Wait, the 4-bit values are in nibbles 0,1,2,3 of each 32-bit half? No, they are in nibbles 0-3 of each 64-bit lane? Let me clarify.
        # After step 3, each 64-bit lane has:
        #   bits 0-3: popcount of bits 0-3
        #   bits 4-7: popcount of bits 4-7
        #   bits 8-11: popcount of bits 8-11
        #   bits 12-15: popcount of bits 12-15
        #   bits 16-19: popcount of bits 16-19
        #   ...
        #   bits 60-63: popcount of bits 60-63
        # So each 64-bit lane has 16 nibbles, each holding a 4-bit popcount.
        # We need to sum all 16 nibbles in each 64-bit lane.
        
        # Method: 
        #   y1 = y0 >> 16
        #   y0 = y0 + y1   # now each 32-bit half has sum of 8 nibbles? No.
        #   Let's do:
        #   y1 = y0 & 0x00FF00FF00FF00FF  # low 8 bits of each 16-bit? No.
        
        # Simpler: use the fact that max sum is 64, so we can do:
        #   y1 = y0 >> 8
        #   y0 = y0 + y1   # sum of adjacent bytes? No, we have nibbles.
        
        # Correct approach: 
        #   y1 = y0 >> 4
        #   y0 = y0 + y1   # now each 8-bit byte has sum of 2 nibbles (max 14)
        #   y1 = y0 >> 8
        #   y0 = y0 + y1   # now each 16-bit word has sum of 4 nibbles (max 28)
        #   y1 = y0 >> 16
        #   y0 = y0 + y1   # now each 32-bit word has sum of 8 nibbles (max 56)
        #   y1 = y0 >> 32
        #   y0 = y0 + y1   # now each 64-bit lane has total popcount in low 32 bits
        
        # But we need to be careful with carries. Since max nibble is 15, after first add, byte max is 30 (no carry to next byte). After second, 16-bit max is 60. After third, 32-bit max is 120. After fourth, 64-bit max is 240. All fit in their respective fields without overflow into adjacent fields? 
        # 15+15=30 < 256 (byte)
        # 30+30=60 < 65536 (16-bit)
        # 60+60=120 < 2^32
        # 120+120=240 < 2^64
        # So no overflow issues.
        
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $8, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $16, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpsrlq  $32, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        
        # Now ymm0 has the popcount in the low 32 bits of each 64-bit lane.
        # We need to store as 64-bit integers. The high 32 bits are 0, so storing the 64-bit value is fine.
        vmovdqu %ymm0, (%rdx)
        
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        jne     .Lvec_loop
    
    .Ltail:
        # Compute remaining = n - (n - remaining_after_vec) = n - (processed)
        # We've processed (n & ~3) elements. Remaining = n - (n & ~3) = n & 3.
        # But we need to be careful: we used rsi and rdx, which have been advanced by 32*(processed/4) = 8*processed.
        # So rsi now points to a + 8*processed, rdx to counts + 8*processed.
        # Remaining count = n - processed = n & 3.
        
        movq    %rdi, %rax
        andq    $3, %rax      # rax = n & 3 = remaining
        
        testq   %rax, %rax
        jz      .Ldone        # if no tail, done
        
        .Ltail_loop:
            movq    (%rsi), %rbx
            popcntq %rbx, %rbx
            movq    %rbx, (%rdx)
            addq    $8, %rsi
            addq    $8, %rdx
            decq    %rax
            jne     .Ltail_loop
        
    .Ldone:
        ret
    .size popcount, .-popcount
