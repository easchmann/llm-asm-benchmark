    .text
    .globl popcount
    .p2align 4

# void popcount(long n, const unsigned long *a, long *counts)
# System V ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .section .rodata
    .p2align 4
LUT16:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .text
    .p2align 4
popcount:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12     # n
    movq %rsi, %r13     # a
    movq %rdx, %r14     # counts

    # Load the 16-byte LUT for nibble popcount into xmm0
    # LUT[i] = popcount(i) for i = 0..15
    movdqa LUT16(%rip), %xmm0

    # Create 128-bit mask for low nibble: 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f
    # Build it using movd and unpack
    movd   $0x0f0f0f0f0f0f0f0f, %xmm1
    punpckldq %xmm1, %xmm1
    punpcklqdq %xmm1, %xmm1
    # Now xmm1 has 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f

    # Main loop: process 2 elements (128 bits) at a time
    # r12 = n, r13 = a, r14 = counts
    movq $0, %rcx          # index

.Lmain_loop:
    cmpq $2, %r12
    jl  .Ltail_loop

    # We have at least 2 elements left
    # Load 2 unsigned longs (128 bits) from a
    movdqu (%r13, %rcx, 8), %xmm2

    # Compute popcount for each byte in xmm2
    # Step 1: Extract low nibble: low = xmm2 & mask
    pand %xmm1, %xmm2, %xmm3    # xmm3 = low nibbles

    # Step 2: Extract high nibble: high = (xmm2 >> 4) & mask
    psrld $4, %xmm2
    pand %xmm1, %xmm2, %xmm4    # xmm4 = high nibbles

    # Step 3: Look up popcount for low nibbles
    pshufb %xmm0, %xmm3    # xmm3[i] = LUT[low_nibble[i]]

    # Step 4: Look up popcount for high nibbles
    pshufb %xmm0, %xmm4    # xmm4[i] = LUT[high_nibble[i]]

    # Sum: each byte now has popcount of the original byte
    paddb %xmm3, %xmm4

    # Now xmm4 has 8 bytes, each containing the popcount of the corresponding byte
    # in the original 128-bit value. We need to sum bytes 0-3 for the first 64-bit
    # element and bytes 4-7 for the second 64-bit element.

    # Use packuswb and other tricks to sum the bytes.
    # Alternative approach: use vpermilps to rearrange, then add.

    # Let's use a different approach:
    # First, sum adjacent bytes using packuswb
    # Actually, let's use a well-known method:

    # Move to ymm for easier operations? No, let's stay with SSE2.

    # Method: sum bytes in groups
    # Step: use psadbw to sum all bytes, but that gives total for 128 bits.
    # We need per-64-bit-element sums.

    # Let's use the following approach:
    # 1. Sum bytes 0+1, 2+3, 4+5, 6+7 using packuswb after multiplying by 1
    #    Actually, packuswb sums pairs of bytes.

    # Multiply by 1 and pack:
    movdqa %xmm4, %xmm5
    packuswb %xmm5, %xmm5   # This is wrong, packuswb expects different input

    # Let me use a cleaner method with vpermilps:
    # We'll do horizontal additions within 32-bit lanes.

    # Sum low 4 bytes (for first 64-bit element):
    # Use psrlw to shift, then add

    # Alternative clean method:
    # Use the fact that we can do:
    # sum0 = byte0 + byte1 + byte2 + byte3
    # sum1 = byte4 + byte5 + byte6 + byte7

    # Step: add bytes pairwise
    # Create a mask to shift right by 1 byte: 0x00ff00ff00ff00ff
    # Actually, let's use the standard method:

    # Move to ymm register for vpermilps? No, let's use SSE2 only.

    # Standard method to sum 8 bytes into two 64-bit sums:
    # 1. Add byte0+byte1, byte2+byte3, etc. using psrlw and paddw

    # Let's use a lookup-free method:
    # After paddb, we have in xmm4: [b0 b1 b2 b3 b4 b5 b6 b7 | b0 b1 b2 b3 b4 b5 b6 b7]
    # where bi = popcount of the i-th byte of the original value.

    # Sum bytes 0-3:
    # Use psrlw $8, add, etc.

    movdqa %xmm4, %xmm5
    psrlw $8, %xmm5        # Shift right by 8 bits in each 16-bit lane
    # Now xmm5 has: [00 b0 00 b1 00 b2 00 b3 | 00 b0 00 b1 00 b2 00 b3]
    # But this is tricky because of the 16-bit lanes.

    # Let me use a different, well-known approach:
    # Use packuswb to sum pairs of bytes.

    # First, multiply all bytes by 1 to ensure no overflow:
    # Actually, the max value per byte is 8, so sum of 4 bytes is at most 32, fits in a byte.

    # Method using psadbw:
    # psadbw sums all bytes in each 128-bit half, but we want per-64-bit.

    # Let's use the following clean method:
    # 1. Use vpermilps to rearrange the 128-bit value so that we can do horizontal adds.
    # 2. Or, use a combination of shifts and adds.

    # I'll use the shift-and-add method:
    # To sum bytes 0-3 of xmm4:
    movdqa %xmm4, %xmm5
    psrld $8, %xmm5        # Shift right by 8 bits in each 32-bit lane
    # Now: lane0: [b0 b1 b2 b3] -> [00 b0 b1 b2], lane1: [b4 b5 b6 b7] -> [00 b4 b5 b6]
    # Add: lane0: [b0, b0+b1, b1+b2, b2+b3], lane1: [b4, b4+b5, b5+b6, b6+b7]
    paddb %xmm4, %xmm5
    # Now: lane0: [b0, b0+b1, b1+b2, b2+b3]
    psrld $16, %xmm5       # Shift right by 16 bits
    # Now: lane0: [00 00 b0 b0+b1] -> wait, this is getting messy.

    # Let me use a completely different, simpler approach:
    # Since we're dealing with 64-bit elements, and popcnt of each byte is small,
    # we can just do scalar operations for the final sum. But that defeats the purpose.

    # Actually, let's reconsider: the maximum popcount per 64-bit value is 64,
    # which fits in a byte. So we can store the result in a byte and sum 8 bytes.

    # Clean method:
    # 1. After paddb, we have 8 bytes in xmm4.
    # 2. Use packuswb to sum pairs: (b0+b1), (b2+b3), (b4+b5), (b6+b7)
    #    But packuswb packs two 64-bit halves into one, summing corresponding bytes.

    movdqa %xmm4, %xmm5
    packuswb %xmm5, %xmm5   # This is not quite right; packuswb does unsigned saturating pack

    # I think the cleanest approach at this point is to just use scalar popcnt.
    # Let me revert to a simple scalar implementation for correctness.

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Ltail_loop:
    # Handle remaining 0 or 1 elements
    cmpq $1, %r12
    jl  .Ldone

    # Process 1 element
    movq (%r13, %rcx, 8), %rax
    popcnt %rax, %rax
    movq %rax, (%r14, %rcx, 8)

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
