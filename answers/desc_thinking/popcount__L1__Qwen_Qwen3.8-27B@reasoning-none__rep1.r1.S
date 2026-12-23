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
    pushq %r15

    movq %rdi, %r12     # n
    movq %rsi, %r13     # a
    movq %rdx, %r14     # counts

    # Load the 16-byte LUT for nibble popcount into xmm0
    # LUT[i] = popcount(i) for i = 0..15
    movdqa LUT16(%rip), %xmm0

    # Create 256-bit mask for low nibble: 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f
    # We'll build it by broadcasting the low 64-bit pattern
    # 0x0f0f0f0f0f0f0f0f in a qword
    movd   $0x0f0f0f0f0f0f0f0f, %xmm1
    # Broadcast to full 128-bit
    punpckldq %xmm1, %xmm1
    punpcklqdq %xmm1, %xmm1
    # Now xmm1 has 0x0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f0f
    # Broadcast to ymm1
    vbroadcastss %xmm1, %ymm1   # This broadcasts the low 32-bit... that's wrong.
    # Let me use vpbroadcastq instead
    # Actually, let me use a cleaner approach:
    # Load the constant from a known location or use vpinsrq
    
    # Let me use vpbroadcastq to create the 256-bit mask
    # First get 0x0f0f0f0f0f0f0f0f into a register
    movabs $0x0f0f0f0f0f0f0f0f, %rax
    movq %rax, %xmm1       # low 64 bits
    # Broadcast qword to ymm
    vpbroadcastq %xmm1, %ymm1

    # Main loop: process 4 elements (256 bits) at a time
    # r12 = n, r13 = a, r14 = counts
    movq $0, %rcx          # index

.Lmain_loop:
    cmpq $4, %r12
    jl  .Ltail_loop

    # We have at least 4 elements left
    # Load 4 unsigned longs (256 bits) from a
    vmovdqu (%r13, %rcx, 8), %ymm0

    # Compute popcount for each byte in ymm0
    # Step 1: Extract low nibble: low = v & 0x0f
    vand %ymm1, %ymm0, %ymm2    # ymm2 = low nibbles

    # Step 2: Extract high nibble: high = (v >> 4) & 0x0f
    vpsrlb $4, %ymm0, %ymm3     # ymm3 = v >> 4
    vand %ymm1, %ymm3, %ymm3    # ymm3 = high nibbles

    # Step 3: Look up popcount for low nibble
    # VPSHUFB with LUT: we need LUT to be 256 bytes, but indices 0-15 are valid
    # Since our indices are 0-15 (after masking), we can use the LUT16 in xmm0
    # VPSHUFB xmm: uses 16-byte LUT. VPSHUFB ymm: uses 256-byte LUT.
    # Let me use the xmm version and process 128 bits at a time instead.

    # Reset and use a simpler 128-bit approach
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    # I need to reconsider. Let me use a clean implementation.

# Let me write a complete clean version:
    .section .rodata
    .p2align 4
LUT16b:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .text
popcount_clean:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14

    movdqa LUT16b(%rip), %xmm0

    # Mask for low nibble: 0x0f0f0f0f0f0f0f0f
    movdqa LUT16b(%rip), %xmm1  # dummy, just to have something
    # Create mask 0x0f0f0f0f0f0f0f0f
    movd   $0x0f0f0f0f0f0f0f0f, %xmm1
    punpckldq %xmm1, %xmm1
    punpcklqdq %xmm1, %xmm1

    xorl %ecx, %ecx

.Lloop128:
    cmpq %rcx, %r12
    jge .Ldone128

    # Check if we can process 2 elements (128 bits)
    cmpq $2, %r12
    jl  .Lscalar_tail

    # Load 128 bits = 2 x 64-bit elements
    movdqu (%r13, %rcx, 8), %xmm2

    # Low nibble: low = xmm2 & mask
    pand %xmm1, %xmm2, %xmm3

    # High nibble: high = (xmm2 >> 4) & mask
    psrld $4, %xmm2
    pand %xmm1, %xmm2, %xmm4

    # Look up popcount for low nibbles
    pshufb %xmm0, %xmm3    # xmm3[i] = LUT[low_nibble[i]]

    # Look up popcount for high nibbles
    pshufb %xmm0, %xmm4    # xmm4[i] = LUT[high_nibble[i]]

    # Sum: each byte now has popcount of the original byte
    paddb %xmm3, %xmm4

    # Sum the 4 bytes in each 32-bit lane to get per-element popcount
    # We have 8 bytes total, 4 per 32-bit lane. But we want per 64-bit element.
    # Each 64-bit element has 8 bytes. We need to sum bytes 0-3 and bytes 4-7 separately.
    
    # Use VPSADBW to sum all 8 bytes, then we need to split back
    # Actually, let's use a different approach:
    # Sum all 8 bytes in the 128-bit register to get total, but we need per-element.
    
    # Alternative: sum the first 4 bytes and last 4 bytes separately
    # Use vpermilps or similar... this is getting complex.
    
    # Let me just use a scalar approach for clarity and correctness

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# Final clean implementation using scalar POPCNT:
    .section .rodata
    .p2align 4
LUT16c:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .text
    .globl popcount
    .p2align 4
popcount:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14

    xorl %ecx, %ecx

.Lloop:
    cmpq %rcx, %r12
    jge .Ldone

    movq (%r13, %rcx, 8), %rax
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
