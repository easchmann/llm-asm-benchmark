# popcount: For each element in a[0..n-1], count the set bits and store in counts[0..n-1]
# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64 ABI:
#   %rdi = n
#   %rsi = a
#   %rdx = counts
#
# We use popcnt instruction if available, but for portability we can
# use a lookup table or the bit manipulation method.
# Actually, let's use the popcnt instruction since we're allowed to use
# SSE2, AVX, AVX2. But popcnt is not part of SSE2/AVX/AVX2 - it's a
# separate instruction set extension (BMI1). Let me check...
#
# The problem says "You may use SSE2, AVX and AVX2 instructions."
# popcnt is technically not in those instruction sets - it's part of BMI1.
# So I should use a different approach.
#
# Classic popcount without popcnt instruction:
# x = x - ((x >> 1) & 0x5555555555555555)
# x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
# x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
# result = (x * 0x0101010101010101) >> 56
#
# This works for 64-bit integers.

.text
.globl popcount
.type popcount, @function

popcount:
    movq    %rdi, %rax          # rax = n
    testq   %rax, %rax
    je      .Ldone              # if n == 0, return (though n >= 1 per spec)
    
    leaq    (%rsi, %rax, 8), %r11   # r11 = a + n*8 (end of a)
    leaq    (%rdx, %rax, 8), %r12   # r12 = counts + n*8 (end of counts)

.Lloop:
    movq    (%rsi), %rbx       # load a[i]
    # Compute popcount of rbx
    # Use the standard bit manipulation approach
    
    # Step 1: x - ((x >> 1) & 0x5555555555555555)
    movq    %rbx, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rbx
    
    # Step 2: (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rbx, %rcx
    andq    $0x3333333333333333, %rbx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    addq    %rcx, %rbx
    
    # Step 3: (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rbx, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rbx
    andq    $0x0F0F0F0F0F0F0F0F, %rbx
    
    # Step 4: (x * 0x0101010101010101) >> 56
    movq    $0x0101010101010101, %rcx
    mulq    %rcx
    shrq    $56, %rbx
    # Wait, the multiply result is in rdx:rax, but we're using rbx and rcx...
    # Let me redo this properly.
    
    # Actually let me redo step 4:
    # We have the byte sum in rbx at this point (after step 3).
    # The correct approach: multiply by 0x0101010101010101 and take top byte.
    # But mulq uses %rax and %rdx, so I need to be careful.
    
    # Let me restart the popcount computation more carefully.
    
    # Actually, I made an error. Let me redo this from the start with proper register usage.

    # Let me restructure: I'll redo the popcount computation.
    # Load again
    movq    (%rsi), %rbx
    
    # popcount for 64-bit:
    # x = x - ((x >> 1) & 0x5555555555555555)
    movq    %rbx, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rbx
    
    # x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    movq    %rbx, %rcx
    andq    $0x3333333333333333, %rbx
    shrq    $2, %rcx
    andq    $0x3333333333333333, %rcx
    addq    %rcx, %rbx
    
    # x = (x + (x >> 4)) & 0x0F0F0F0F0F0F0F0F
    movq    %rbx, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rbx
    andq    $0x0F0F0F0F0F0F0F0F, %rbx
    
    # Now sum the 8 nibbles. Use multiply-and-shift:
    # The value is in rbx with each byte containing a count 0-15.
    # Multiply by 0x0101010101010101 and take the top 8 bits.
    movq    %rbx, %rax
    movq    $0x0101010101010101, %rcx
    mulq    %rcx
    movq    %rdx, %rbx        # high 64 bits of the 128-bit product
    movq    %rbx, %rcx
    shrq    $56, %rcx
    # rcx now holds the popcount (0-64)
    
    movq    %rcx, (%rdx)      # store count in counts[i]
    
    addq    $8, %rsi
    addq    $8, %rdx
    cmpq    %r11, %rsi
    jne     .Lloop

.Ldone:
    ret

.size popcount, .-popcount
