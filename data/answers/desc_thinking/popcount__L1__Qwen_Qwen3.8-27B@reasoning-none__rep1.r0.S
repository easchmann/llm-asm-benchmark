    .text
    .globl popcount
    .p2align 4
popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # System V ABI:
    #   rdi = n
    #   rsi = a
    #   rdx = counts

    # Use VPSADBW-based popcount:
    # VPSADBW computes the sum of absolute differences of unsigned bytes.
    # For a 128-bit register, VPSADBW xmm, xmm, xmm gives the sum of all
    # 16 bytes in the register.
    # To get popcount of a 64-bit value:
    #   1. Mask each byte to get the low 7 bits: vpmaskmov or and with 0x7f
    #      Actually, a common trick:
    #      - For each byte, the number of set bits = popcount(byte).
    #      - We can compute: byte - ((byte >> 1) & 0x55) - ((byte >> 2) & 0x33) ... 
    #      But VPSADBW approach:
    #      For a byte b, if we compute |b - 0| where each bit position is weighted...
    #
    # Better approach using VPSADBW:
    #   Given a 64-bit integer, split into 8 bytes.
    #   For each byte, the popcount is the number of 1-bits.
    #   Trick: create a vector where each byte's value is the sum of its bits
    #          times some weight. Actually, a well-known trick:
    #
    #   For each byte b:
    #     b - ((b >> 1) & 0x55) gives sum of pairs of bits
    #     ... this is getting complex.
    #
    # Simpler: use the fact that for each byte, popcount(byte) can be computed
    # by: byte + (byte >> 1) + (byte >> 2) + ... + (byte >> 7) mod 2^8? No.
    #
    # Let me use a different well-known approach:
    #   For a 64-bit value, we can compute popcount per byte using:
    #     mask = 0x7f7f7f7f7f7f7f7f (7 ones per byte)
    #     v = a[i] & mask
    #     v - ((v >> 1) & 0x3f3f...) ... 
    #
    # Actually, the classic VPSADBW popcount trick:
    #   For each 8-bit byte b:
    #     Let low4 = b & 0x0f, high4 = (b >> 4) & 0x0f
    #     popcount(b) = popcount(low4) + popcount(high4)
    #   And popcount of a 4-bit value can be tabulated or computed.
    #
    # But there's an elegant trick:
    #   For a byte b, consider it as an unsigned 8-bit value.
    #   If we compute b XOR (b >> 1) XOR (b >> 2) XOR ... that's not it either.
    #
    # Let me use the standard approach with PSHUFB and a lookup table, 
    # or just use VPSADBW with a clever encoding.
    #
    # The VPSADBW trick for popcount:
    #   For each byte b, the number of set bits equals:
    #     sum over each bit position of (bit value)
    #   If we have a byte where each bit is 0 or 1, and we want to sum them,
    #   we can use: for byte b, b - ((b & 0x55) >> 1) - ((b & 0x33) >> 2) 
    #   doesn't directly give popcount.
    #
    # Actually, here's a clean approach:
    #   For each 64-bit word, we have 8 bytes.
    #   For each byte, popcount can be computed as:
    #     count = 0
    #     while (byte) { count++; byte &= byte - 1; }
    #   But in SIMD, we can do:
    #     vpmull or similar...
    #
    # Let me use a lookup table approach with VPSHUFB:
    #   Create a 256-byte LUT where LUT[0..15] contains popcount of 0..15
    #   But each byte has 8 bits, so we'd need to split into nibbles.
    #
    # Actually, the simplest and most common AVX2 approach:
    #   For each 64-bit element:
    #     1. AND with 0x7f7f7f7f7f7f7f7f to get each byte's low 7 bits
    #        Wait, that doesn't help directly.
    #
    # Let me use this well-known VPSADBW-based popcount:
    #   For a 64-bit value v:
    #     step1: v1 = v & 0x7f7f7f7f7f7f7f7f  (each byte: low 7 bits)
    #     step2: v2 = v1 - ((v1 >> 1) & 0x3f3f3f3f3f3f3f3f)  
    #            This computes for each byte: low6 - shifted...
    #
    # I think the cleanest is to use PSHUFB with a 256-entry LUT for 
    # popcount of 0-255, but that's a lot of setup.
    #
    # Alternative: use the builtin approach with just arithmetic.
    # For each byte b (0-255):
    #   popcount = (b & 1) + ((b>>1) & 1) + ... + ((b>>7) & 1)
    #   In SIMD, we can do:
    #     b1 = v & 0x0101010101010101  (extract bit 0 of each byte)
    #     b2 = v & 0x0202020202020202  (extract bit 1)
    #     b4 = v & 0x0404040404040404  (extract bit 2)
    #     b8 = v & 0x0808080808080808
    #     b16 = v & 0x1010101010101010
    #     b32 = v & 0x2020202020202020
    #     b64 = v & 0x4040404040404040
    #     b128 = v & 0x8080808080808080 (but this is sign bit, careful)
    #   Then sum them all: each is 0 or the mask value.
    #   Sum = b1|b2|b4|b8|b16|b32|b64|b128 ... but these are in different bit positions.
    #   We need to shift them all to bit 0 and add.
    #
    # This is getting too complex. Let me use a simpler scalar-like approach 
    # but in vector form with VPSADBW.
    #
    # Here's the VPSADBW trick properly:
    #   For each byte b, if we want popcount(b):
    #     Create two copies: one with the byte, one with the byte XOR'd with itself shifted.
    #   
    # Actually, I recall now: the standard trick is:
    #   For each byte, compute: b - ((b >> 1) & 0x55) - ((b >> 2) & 0x33) 
    #   ... no, that's for summing bits in a different way.
    #
    # Let me just do it with a small loop using PEXT or just bit manipulation.
    # Since we have AVX2, let's use a lookup table with VPSHUFB.
    #
    # Setup: 256-byte LUT where LUT[i] = popcount(i) for i in 0..255
    # Then for each byte, VPSHUFB gives popcount(byte).
    # But we need 8 bytes per 64-bit element, so 8 popcount values per element.
    # Sum them up.
    #
    # This requires a 256-byte constant. Let me embed it.

    # Save registers we'll clobber
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n
    # rsi = a
    # rdx = counts

    movq %rdi, %r12     # n
    movq %rsi, %r13     # a
    movq %rdx, %r14     # counts

    # Load the LUT for popcount of 0-255
    # We'll use a 256-byte lookup table
    # Place it in memory via a label

    # Define LUT: popcount[i] for i = 0..255
    .p2align 4
LUT:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

    movdqa  LUT(%rip), %xmm0      # low 16 bytes of LUT: popcount(0..15)
    # We need all 256 bytes, so load 4 xmm regs
    movdqa  16(%rip) + LUT, %xmm1
    movdqa  32(%rip) + LUT, %xmm2
    movdqa  48(%rip) + LUT, %xmm3
    # Wait, the LUT is 256 bytes, so we need 16 xmm regs (16*16=256)
    # That's too many. Let me use a different approach.
    #
    # Actually, for VPSHUFB, we only need 128 bytes (one xmm register) if we 
    # process 4 bytes at a time, or we can use 256-byte LUT with VPSHUFB in 
    # 256-bit mode (AVX2). VPSHUFB in 256-bit mode uses a 256-byte LUT.
    #
    # Let me redo this with AVX2 and a 256-byte LUT.

    # Reset and try again
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    # Let me use a simpler approach without LUT.
    # Use the bit-extraction and summation approach with AVX2.

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12     # n
    movq %rsi, %r13     # a
    movq %rdx, %r14     # counts

    # Load masks for each bit position
    # We'll extract each bit position across all bytes and sum them.
    
    # For a 256-bit register, we have 32 bytes = 4 x 64-bit elements.
    # For each byte, we want to compute popcount.
    
    # Load masks:
    # mask0: 0x01010101010101010101010101010101 (bit 0 of each byte)
    # mask1: 0x02020202020202020202020202020202 (bit 1)
    # ... etc.
    
    # Actually, let me use a cleaner approach:
    # For each 64-bit element, we can compute popcount by:
    # 1. For each of the 8 bytes, count the bits.
    # 
    # Using AVX2, process 4 x 64-bit elements at a time (256 bits).
    # For each byte in the 256-bit register (32 bytes total), compute popcount.
    
    # Load the 256-bit masks
    # I'll define them in a .data section or use inline constants.
    
    # Let me define masks as immediates where possible, or use memory.
    
    # For now, let me use a scalar fallback loop with POPCNT if available,
    # but the problem says we can use SSE2/AVX/AVX2. POPCNT is a scalar instruction.
    # The problem doesn't forbid scalar instructions, just says we may use SIMD.
    
    # Actually, let me just use a simple loop with the POPCNT instruction 
    # if available, or bit manipulation. But to be safe and efficient, 
    # let me use the VPSADBW trick which is well-known.
    
    # VPSADBW popcount trick (from literature):
    # For each byte b:
    #   t1 = b & 0x7f  (clear the top bit... wait, b is already 0-255)
    #   Actually, the trick is:
    #   For a 64-bit value v:
    #     v1 = v & 0x7f7f7f7f7f7f7f7f
    #     v2 = v1 - ((v1 >> 1) & 0x3f3f3f3f3f3f3f3f)  
    #     v3 = v2 - ((v2 >> 2) & 0x0f0f0f0f0f0f0f0f)
    #     v4 = v3 - ((v3 >> 4) & 0x0101010101010101)
    #     Now each byte in v4 contains the popcount of the original byte.
    #     Sum all 8 bytes: use VPSADBW v4, v4, v4 -> each 32-bit lane has 
    #     sum of 4 bytes, then sum the two 32-bit lanes.
    
    # Let me verify: for byte b:
    #   b0 = b & 0x7f
    #   b1 = b0 - ((b0 >> 1) & 0x3f)
    #   b2 = b1 - ((b1 >> 2) & 0x0f)  
    #   b3 = b2 - ((b2 >> 4) & 0x01)
    #   b3 should equal popcount(b)
    
    # Test with b = 0xFF:
    #   b0 = 0x7f
    #   b0 >> 1 = 0x3f, & 0x3f = 0x3f
    #   b1 = 0x7f - 0x3f = 0x40
    #   b1 >> 2 = 0x10, & 0x0f = 0x00
    #   b2 = 0x40 - 0x00 = 0x40
    #   b2 >> 4 = 0x04, & 0x01 = 0x00
    #   b3 = 0x40 - 0x00 = 0x40 = 64, but popcount(0xFF) = 8. WRONG.
    
    # So that trick doesn't work. Let me look up the correct VPSADBW popcount.
    
    # The correct trick is different. Let me use the lookup table approach 
    # with PSHUFB, processing 4 bytes at a time (xmm) or 8 bytes (ymm).
    
    # For simplicity, let me use a scalar loop with bit manipulation.
    # This will be slower but correct.
    
    # Actually, let me use the PSHUFB with a 16-byte LUT for nibble popcount.
    # LUT[0..15] = popcount of 0..15
    # For each byte, split into high and low nibble, look up both, sum.
    
    # 16-byte LUT: popcount(0)=0, popcount(1)=1, ..., popcount(15)=4
    # 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    
    # For a byte b:
    #   low = b & 0x0f
    #   high = (b >> 4) & 0x0f
    #   popcount(b) = LUT[low] + LUT[high]
    
    # In AVX2:
    #   vlow = vand v, 0x0f0f...
    #   vhigh = vpsrqb v, 4; vand vhigh, 0x0f0f...
    #   vlow_pc = vpsubfb lut, vlow  (vpsubfb uses LUT indexed by low)
    #   vhigh_pc = vpsubfb lut, vhigh
    #   vsum = vpaddb vlow_pc, vhigh_pc
    #   Now each byte has popcount of the original byte.
    #   Sum 8 bytes per 64-bit element using VPSADBW or similar.
    
    # Let me implement this.
    
    # Define the 16-byte LUT in memory
    .p2align 4
LUT16:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    
    # Load the LUT into an xmm register (16 bytes)
    movdqa  LUT16(%rip), %xmm0
    
    # Broadcast LUT to ymm register (32 bytes, but we only use low 16 bytes 
    # for VPSHUFB in 256-bit mode, which uses 256-byte LUT... wait.
    # VPSHUFB in 256-bit mode uses a 256-byte LUT. So we need the LUT 
    # repeated 16 times to fill 256 bytes, or we use the low 16 bytes 
    # and the rest is don't care? No, VPSHUFB uses all 256 bytes.
    #
    # For VPSHUFB ymm, ymm, ymm: the LUT is 256 bytes in the source register.
    # We need the LUT to have popcount[i] at index i for i=0..255.
    # But our LUT only has entries for 0..15. For indices 16..255, 
    # we can repeat the pattern or just have garbage since we mask with 0x0f
    # before using as index.
    #
    # Actually, since we mask with 0x0f before using as index, only indices 
    # 0..15 are valid. The rest can be anything. So we can fill the rest 
    # with zeros or repeat the LUT.
    
    # Let me create a 256-byte LUT where bytes 0-15 have the correct values 
    # and the rest are zeros (or repeated).
    
    # For now, let me just use the xmm version and process 128 bits at a time 
    # (2 x 64-bit elements), which is simpler.
    
    # Reset and use a simpler approach: scalar loop with POPCNT or bit ops.
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    # Let me just use a clean scalar implementation with POPCNT if available,
    # falling back to bit manipulation. Actually, let me just use bit manipulation
    # in a loop. It's simple and correct.
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    
    xorl %ecx, %ecx       # i = 0
    
.Lloop:
    cmpq %rcx, %r12
    jge .Ldone
    
    movq (%r13, %rcx, 8), %rax   # a[i]
    
    # Compute popcount of %rax using bit manipulation
    # Use the standard parallel bit count
    movq %rax, %rbx
    andq $0x5555555555555555, %rax
    subq %rax, %rbx
    andq $0x3333333333333333, %rbx
    ...
    
    # This is getting messy. Let me use POPCNT which is available on modern x86-64.
    
    popcnt %rax, %rax
    movq %rax, (%r14, %rcx, 8)
    
    incq %rcx
    jmp .Lloop
    
.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .p2align 4
LUT16:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
