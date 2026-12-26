/* sort8.s
 * void sort8(long n, long *a)
 * Sorts each block of 8 consecutive 64-bit integers in the array.
 * x86-64 Linux, System V calling convention.
 * Uses SSE/AVX2 instructions.
 */

    .globl sort8
    .type sort8, @function

sort8:
    pushq   %r12
    movq    %rdi, %r12       # r12 = n
    shrq    $3, %r12         # r12 = n / 8 (number of blocks)
    testq   %r12, %r12
    je      .Ldone

.Lloop:
    # Load 8 64-bit integers into 4 XMM registers
    movdqu  (%rsi),     %xmm0
    movdqu  16(%rsi),   %xmm1
    movdqu  32(%rsi),   %xmm2
    movdqu  48(%rsi),   %xmm3

    # Sorting network for 8 elements using compare-exchange (min/max) pairs
    # Each "CS(i,j)" means: min goes to index i, max goes to index j.
    # We map logical indices 0-7 to:
    #   xmm0: [0, 1]
    #   xmm1: [2, 3]
    #   xmm2: [4, 5]
    #   xmm3: [6, 7]

    # Step 1: CS(0,1), CS(2,3), CS(4,5), CS(6,7)
    # These are intra-register sorts (sort the two elements within each XMM).
    # To sort two 64-bit integers in one XMM register:
    #   1. Swap the two 64-bit lanes (vpshufd $0x31 swaps 32-bit halves, which effectively swaps the two 64-bit ints)
    #   2. vminsq and vmaxsq
    #   3. Blend: take low lane from min, high lane from max

    # Sort xmm0
    vpsrld  $32, %xmm0, %xmm4      # high 32 bits -> low, low 32 bits zeroed? No, vpshufd is better.
    # Actually, vpshufd $0x31 swaps the two 32-bit words in each 64-bit half? No.
    # xmm register layout: [32bit 0, 32bit 1, 32bit 2, 32bit 3]
    # 64-bit int 0 is in [32bit 0, 32bit 1]
    # 64-bit int 1 is in [32bit 2, 32bit 3]
    # To swap the two 64-bit integers, we need to swap [0,1] with [2,3].
    # vpshufd $0x31: dst[0]=src[1], dst[1]=src[0], dst[2]=src[3], dst[3]=src[2]
    # This swaps the two 32-bit words of the first 64-bit int AND the two 32-bit words of the second 64-bit int.
    # That's NOT what we want. We want to swap the 64-bit blocks.
    
    # Correct way to swap two 64-bit integers in an XMM register:
    # Use vpshufd with a mask that moves element 2->0, 3->1, 0->2, 1->3?
    # vpshufd $0x4E? Let's check.
    # Index bits: dst[3] from src[?], dst[2] from src[?], dst[1] from src[?], dst[0] from src[?]
    # We want: dst[0]=src[2], dst[1]=src[3], dst[2]=src[0], dst[3]=src[1]
    # Mask: 0b01_00_11_10 = 0x36? No.
    # dst[3]=src[1], dst[2]=src[0], dst[1]=src[3], dst[0]=src[2]
    # Mask bits (from high to low for dst3, dst2, dst1, dst0):
    # dst3 from src[1] -> 01
    # dst2 from src[0] -> 00
    # dst1 from src[3] -> 11
    # dst0 from src[2] -> 10
    # Binary: 01 00 11 10 = 0x4E
    
    # Let's use vpshufd $0x4E to swap the two 64-bit integers.
    
    # Sort xmm0
    vpshufd $0x4E, %xmm0, %xmm4
    vpminsq %xmm0, %xmm4, %xmm5    # xmm5 = [min, min]
    vpmaxsq %xmm0, %xmm4, %xmm4    # xmm4 = [max, max]
    vpblendd $0x2, %xmm4, %xmm5, %xmm0  # xmm0 = [min, max]

    # Sort xmm1
    vpshufd $0x4E, %xmm1, %xmm4
    vpminsq %xmm1, %xmm4, %xmm5
    vpmaxsq %xmm1, %xmm4, %xmm4
    vpblendd $0x2, %xmm4, %xmm5, %xmm1

    # Sort xmm2
    vpshufd $0x4E, %xmm2, %xmm4
    vpminsq %xmm2, %xmm4, %xmm5
    vpmaxsq %xmm2, %xmm4, %xmm4
    vpblendd $0x2, %xmm4, %xmm5, %xmm2

    # Sort xmm3
    vpshufd $0x4E, %xmm3, %xmm4
    vpminsq %xmm3, %xmm4, %xmm5
    vpmaxsq %xmm3, %xmm4, %xmm4
    vpblendd $0x2, %xmm4, %xmm5, %xmm3

    # Step 2: CS(0,2), CS(1,3), CS(4,6), CS(5,7)
    # CS(0,2): compare xmm0[0] and xmm1[0]
    # CS(1,3): compare xmm0[1] and xmm1[1]
    # These are lane-aligned between xmm0 and xmm1.
    vpminsq %xmm0, %xmm1, %xmm4
    vpmaxsq %xmm0, %xmm1, %xmm5
    movdqa  %xmm4, %xmm0
    movdqa  %xmm5, %xmm1

    # CS(4,6): compare xmm2[0] and xmm3[0]
    # CS(5,7): compare xmm2[1] and xmm3[1]
    vpminsq %xmm2, %xmm3, %xmm4
    vpmaxsq %xmm2, %xmm3, %xmm5
    movdqa  %xmm4, %xmm2
    movdqa  %xmm5, %xmm3

    # Step 3: CS(0,4), CS(1,5), CS(2,6), CS(3,7)
    # CS(0,4): compare xmm0[0] and xmm2[0]
    # CS(1,5): compare xmm0[1] and xmm2[1]
    vpminsq %xmm0, %xmm2, %xmm4
    vpmaxsq %xmm0, %xmm2, %xmm5
    movdqa  %xmm4, %xmm0
    movdqa  %xmm5, %xmm2

    # CS(2,6): compare xmm1[0] and xmm3[0]
    # CS(3,7): compare xmm1[1] and xmm3[1]
    vpminsq %xmm1, %xmm3, %xmm4
    vpmaxsq %xmm1, %xmm3, %xmm5
    movdqa  %xmm4, %xmm1
    movdqa  %xmm5, %xmm3

    # Step 4: CS(1,2), CS(5,6)
    # CS(1,2): compare xmm0[1] and xmm1[0]
    # These are misaligned.
    # Swap xmm1 to bring element 2 (originally at lane 0) to lane 1? No.
    # We need to compare xmm0 lane 1 with xmm1 lane 0.
    # If we swap xmm1, lane 0 becomes old lane 1 (element 3), lane 1 becomes old lane 0 (element 2).
    # Then comparing xmm0 with swapped_xmm1:
    #   Lane 0: xmm0[0] vs xmm1[1] (element 3) - not what we want
    #   Lane 1: xmm0[1] vs xmm1[0] (element 2) - this is CS(1,2)
    # So we can extract the result from Lane 1 of the min/max.
    
    vpshufd $0x4E, %xmm1, %xmm4   # xmm4 = [e3, e2]
    vpminsq %xmm0, %xmm4, %xmm5   # Lane 1: min(e1, e2)
    vpmaxsq %xmm0, %xmm4, %xmm4   # Lane 1: max(e1, e2)
    # Update xmm0 Lane 1 with min
    vpblendd $0x2, %xmm5, %xmm0, %xmm0
    # Update xmm1 Lane 0 with max
    # max is in xmm4 Lane 1. Move it to Lane 0.
    vpshufd $0x4E, %xmm4, %xmm5   # xmm5 = [max, ...]
    vpblendd $0x1, %xmm5, %xmm1, %xmm1

    # CS(5,6): compare xmm2[1] and xmm3[0]
    vpshufd $0x4E, %xmm3, %xmm4   # xmm4 = [e7, e6]
    vpminsq %xmm2, %xmm4, %xmm5   # Lane 1: min(e5, e6)
    vpmaxsq %xmm2, %xmm4, %xmm4   # Lane 1: max(e5, e6)
    vpblendd $0x2, %xmm5, %xmm2, %xmm2
    vpshufd $0x4E, %xmm4, %xmm5
    vpblendd $0x1, %xmm5, %xmm3, %xmm3

    # Step 5: CS(0,2), CS(4,6)
    # Aligned between xmm0/xmm1 and xmm2/xmm3
    vpminsq %xmm0, %xmm1, %xmm4
    vpmaxsq %xmm0, %xmm1, %xmm5
    movdqa  %xmm4, %xmm0
    movdqa  %xmm5, %xmm1

    vpminsq %xmm2, %xmm3, %xmm4
    vpmaxsq %xmm2, %xmm3, %xmm5
    movdqa  %xmm4, %xmm2
    movdqa  %xmm5, %xmm3

    # Step 6: CS(1,4), CS(3,6)
    # CS(1,4): compare xmm0[1] and xmm2[0]
    vpshufd $0x4E, %xmm2, %xmm4   # xmm4 = [e5, e4]
    vpminsq %xmm0, %xmm4, %xmm5   # Lane 1: min(e1, e4)
    vpmaxsq %xmm0, %xmm4, %xmm4   # Lane 1: max(e1, e4)
    vpblendd $0x2, %xmm5, %xmm0, %xmm0
    vpshufd $0x4E, %xmm4, %xmm5
    vpblendd $0x1, %xmm5, %xmm2, %xmm2

    # CS(3,6): compare xmm1[1] and xmm3[0]
    vpshufd $0x4E, %xmm3, %xmm4
    vpminsq %xmm1, %xmm4, %xmm5
    vpmaxsq %xmm1, %xmm4, %xmm4
    vpblendd $0x2, %xmm5, %xmm1, %xmm1
    vpshufd $0x4E, %xmm4, %xmm5
    vpblendd $0x1, %xmm5, %xmm3, %xmm3

    # Step 7: CS(2,4)
    # Aligned: xmm1[0] vs xmm2[0]
    vpminsq %xmm1, %xmm2, %xmm4
    vpmaxsq %xmm1, %xmm2, %xmm5
    movdqa  %xmm4, %xmm1
    movdqa  %xmm5, %xmm2

    # Step 8: CS(1,2), CS(5,6)
    # Same pattern as Step 4
    vpshufd $0x4E, %xmm1, %xmm4
    vpminsq %xmm0, %xmm4, %xmm5
    vpmaxsq %xmm0, %xmm4, %xmm4
    vpblendd $0x2, %xmm5, %xmm0, %xmm0
    vpshufd $0x4E, %xmm4, %xmm5
    vpblendd $0x1, %xmm5, %xmm1, %xmm1

    vpshufd $0x4E, %xmm3, %xmm4
    vpminsq %xmm2, %xmm4, %xmm5
    vpmaxsq %xmm2, %xmm4, %xmm4
    vpblendd $0x2, %xmm5, %xmm2, %xmm2
    vpshufd $0x4E, %xmm4, %xmm5
    vpblendd $0x1, %xmm5, %xmm3, %xmm3

    # Store back
    movdqu  %xmm0, (%rsi)
    movdqu  %xmm1, 16(%rsi)
    movdqu  %xmm2, 32(%rsi)
    movdqu  %xmm3, 48(%rsi)

    addq    $64, %rsi
    decq    %r12
    jnz     .Lloop

.Ldone:
    popq    %r12
    ret
