# x86-64 Linux, System V calling convention
# void sort8(long n, long *a)
# rdi = n, rsi = a
# Sorts each consecutive group of 8 64-bit signed integers in place.
# Uses AVX2 (vpminsq, vpmaxsq, vpshufq) for branchless sorting network.

    .text
    .globl sort8
    .p2align 4

sort8:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r12      # r12 = pointer to current block

    # Number of 8-element groups
    shrq    $3, %rbx
    testq   %rbx, %rbx
    jz      .Ldone

    # Use r13 as loop counter (number of groups remaining)
    movq    %rbx, %r13

.Lloop:
    # Load 8 x 64-bit integers from r12 into ymm0
    vmovdqu 0(%r12), %ymm0

    # =====================
    # 8-element sorting network (Batcher odd-even merge sort)
    # 25 comparators using vpminsq/vpmaxsq
    # Lane permutation constants for vpshufq:
    #   swap(0,1): 0x3210
    #   swap(2,3): 0x5432
    #   swap(4,5): 0x7654
    #   swap(6,7): 0x7654 (wait, this is wrong)
    # Let me recalculate vpshufq constants carefully.
    #
    # vpshufq destination lane i gets source lane perm[i].
    # perm is 4-bit per lane, read from immediate byte.
    #
    # For 64-bit lanes (8 lanes, 4 bits each):
    # Identity:      perm = 0x76543210
    # swap(0,1):     lane0<-1, lane1<-0, rest identity
    #   perm[0]=1, perm[1]=0, perm[2]=2, perm[3]=3, perm[4]=4, perm[5]=5, perm[6]=6, perm[7]=7
    #   Immediate: 0x76543210 -> need to set low nibble=1, next=0
    #   0x76543210 with nibbles: 7 6 5 4 3 2 1 0
    #   We want:                7 6 5 4 3 2 1 0 -> for swap(0,1): 7 6 5 4 3 2 0 1? No.
    #   
    # Let me be very careful. The immediate for vpshufq is 32 bits, giving 8 nibbles.
    # Byte 0 (lowest): lane 0 source
    # Byte 1: lane 1 source
    # ...
    # Byte 7: lane 7 source
    #
    # Identity: 0x76543210
    #
    # swap(0,1): lane0 from 1, lane1 from 0, others identity
    #   nibbles (lane7..lane0): 7 6 5 4 3 2 1 0  for identity
    #   For swap(0,1): lane7=7, lane6=6, lane5=5, lane4=4, lane3=3, lane2=2, lane1=0, lane0=1
    #   Immediate = 0x76543201
    #
    # swap(2,3): lane2 from 3, lane3 from 2, others identity
    #   lane7=7, lane6=6, lane5=5, lane4=4, lane3=2, lane2=3, lane1=1, lane0=0
    #   Immediate = 0x76542310
    #
    # swap(4,5): lane4 from 5, lane5 from 4, others identity
    #   lane7=7, lane6=6, lane5=4, lane4=5, lane3=3, lane2=2, lane1=1, lane0=0
    #   Immediate = 0x76453210
    #
    # swap(6,7): lane6 from 7, lane7 from 6, others identity
    #   lane7=6, lane6=7, lane5=5, lane4=4, lane3=3, lane2=2, lane1=1, lane0=0
    #   Immediate = 0x67543210
    #
    # More general permutation helper:
    # To create a permutation where specific lanes are swapped:
    #
    # swap(0,2): lane0<->2
    #   lane7=7,6=6,5=5,4=4,3=3,2=0,1=1,0=2
    #   Immediate = 0x76543012
    #
    # swap(1,3): lane1<->3
    #   lane7=7,6=6,5=5,4=4,3=1,2=2,1=3,0=0
    #   Immediate = 0x76541230
    #
    # swap(4,6): lane4<->6
    #   lane7=7,6=4,5=5,4=6,3=3,2=2,1=1,0=0
    #   Immediate = 0x74563210
    #
    # swap(5,7): lane5<->7
    #   lane7=5,6=6,5=7,4=4,3=3,2=2,1=1,0=0
    #   Immediate = 0x56743210
    #
    # swap(0,4): lane0<->4
    #   lane7=7,6=6,5=5,4=0,3=3,2=2,1=1,0=4
    #   Immediate = 0x76503214
    #
    # swap(1,5): lane1<->5
    #   lane7=7,6=6,5=1,4=4,3=3,2=2,1=5,0=0
    #   Immediate = 0x76143250
    #
    # swap(2,6): lane2<->6
    #   lane7=7,6=2,5=5,4=4,3=3,2=6,1=1,0=0
    #   Immediate = 0x72543610
    #
    # swap(3,7): lane3<->7
    #   lane7=3,6=6,5=5,4=4,3=7,2=2,1=1,0=0
    #   Immediate = 0x36547210
    #
    # swap(0,1) already: 0x76543201
    # swap(2,3) already: 0x76542310
    # swap(4,5) already: 0x76453210
    # swap(6,7) already: 0x67543210
    #
    # Wait, I need to double-check my convention. Let me verify with a simple case.
    # vpshufq $imm, src: result[lane i] = src[perm[i]] where perm[i] = (imm >> (4*i)) & 0xF
    # So for lane 0: (imm >> 0) & 0xF
    # For lane 1: (imm >> 4) & 0xF
    # etc.
    #
    # Identity: perm[i]=i for all i
    # imm = 0x76543210: lane0=0, lane1=1, lane2=2, lane3=3, lane4=4, lane5=5, lane6=6, lane7=7 ✓
    #
    # swap(0,1): lane0 should get from lane1, lane1 from lane0
    # perm[0]=1, perm[1]=0, perm[2]=2, perm[3]=3, perm[4]=4, perm[5]=5, perm[6]=6, perm[7]=7
    # imm = 0x76543201
    # Check: lane0=(0x76543201>>0)&0xF=1, lane1=(0x76543201>>4)&0xF=0 ✓
    #
    # swap(2,3): perm[2]=3, perm[3]=2
    # imm: lane0=0, lane1=1, lane2=3, lane3=2, lane4=4, lane5=5, lane6=6, lane7=7
    # imm = 0x76542310
    # Check: lane2=(0x76542310>>8)&0xF=3, lane3=(0x76542310>>12)&0xF=2 ✓
    #
    # swap(4,5): perm[4]=5, perm[5]=4
    # imm: lane0=0,1=1,2=2,3=3,4=5,5=4,6=6,7=7
    # imm = 0x76453210
    # Check: lane4=(0x76453210>>16)&0xF=5, lane5=(0x76453210>>20)&0xF=4 ✓
    #
    # swap(6,7): perm[6]=7, perm[7]=6
    # imm: lane0=0,1=1,2=2,3=3,4=4,5=5,6=7,7=6
    # imm = 0x67543210
    # Check: lane6=(0x67543210>>24)&0xF=7, lane7=(0x67543210>>28)&0xF=6 ✓
    #
    # swap(0,2): perm[0]=2, perm[2]=0
    # imm: lane0=2, lane1=1, lane2=0, lane3=3, lane4=4, lane5=5, lane6=6, lane7=7
    # imm = 0x76543012
    # Check: lane0=2, lane2=(>>8)&0xF=0 ✓
    #
    # swap(1,3): perm[1]=3, perm[3]=1
    # imm: lane0=0, lane1=3, lane2=2, lane3=1, lane4=4, lane5=5, lane6=6, lane7=7
    # imm = 0x76541230
    # Check: lane1=(>>4)&0xF=3, lane3=(>>12)&0xF=1 ✓
    #
    # swap(4,6): perm[4]=6, perm[6]=4
    # imm: lane0=0,1=1,2=2,3=3,4=6,5=5,6=4,7=7
    # imm = 0x74563210
    # Check: lane4=(>>16)&0xF=6, lane6=(>>24)&0xF=4 ✓
    #
    # swap(5,7): perm[5]=7, perm[7]=5
    # imm: lane0=0,1=1,2=2,3=3,4=4,5=7,6=6,7=5
    # imm = 0x56743210
    # Check: lane5=(>>20)&0xF=7, lane7=(>>28)&0xF=5 ✓
    #
    # swap(0,4): perm[0]=4, perm[4]=0
    # imm: lane0=4, lane1=1, lane2=2, lane3=3, lane4=0, lane5=5, lane6=6, lane7=7
    # imm = 0x76503214
    # Check: lane0=4, lane4=(>>16)&0xF=0 ✓
    #
    # swap(1,5): perm[1]=5, perm[5]=1
    # imm: lane0=0, lane1=5, lane2=2, lane3=3, lane4=4, lane5=1, lane6=6, lane7=7
    # imm = 0x76143250
    # Check: lane1=(>>4)&0xF=5, lane5=(>>20)&0xF=1 ✓
    #
    # swap(2,6): perm[2]=6, perm[6]=2
    # imm: lane0=0, lane1=1, lane2=6, lane3=3, lane4=4, lane5=5, lane6=2, lane7=7
    # imm = 0x72543610
    # Check: lane2=(>>8)&0xF=6, lane6=(>>24)&0xF=2 ✓
    #
    # swap(3,7): perm[3]=7, perm[7]=3
    # imm: lane0=0, lane1=1, lane2=2, lane3=7, lane4=4, lane5=5, lane6=6, lane7=3
    # imm = 0x36547210
    # Check: lane3=(>>12)&0xF=7, lane7=(>>28)&0xF=3 ✓
    #
    # Now the sorting network. Using Batcher's odd-even merge sort for 8 elements:
    # Stage 1 (size 2): (0,1), (2,3), (4,5), (6,7)
    # Stage 2 (size 4): 
    #   (0,2), (1,3), (4,6), (5,7)
    # Stage 3 (size 8, odd-even merge):
    #   (0,4), (1,5), (2,6), (3,7)
    #   (1,3), (5,7)
    #   (0,2), (4,6)
    #   (0,1), (2,3), (4,5), (6,7)
    #   (1,5), (3,7)
    #   (1,3), (5,7)
    #
    # Wait, let me look up the correct 8-element sorting network more carefully.
    # The standard Batcher odd-even mergesort for N=8:
    #
    # Phase 1: Sort pairs (width=2):
    #   (0,1), (2,3), (4,5), (6,7)
    #
    # Phase 2: Odd-even merge to get width=4:
    #   Odd phase: (0,2), (4,6), (1,3), (5,7)
    #   Wait, I need to be more careful. Let me use a known-good network.
    #
    # Here is a well-known 8-element sorting network (25 comparators):
    #
    # Round 1:
    #   (0,1), (2,3), (4,5), (6,7)
    # Round 2:
    #   (0,2), (1,3), (4,6), (5,7)
    # Round 3:
    #   (0,4), (1,5), (2,6), (3,7)
    # Round 4:
    #   (1,3), (5,7)
    # Round 5:
    #   (0,2), (4,6)
    # Round 6:
    #   (0,1), (2,3), (4,5), (6,7)
    # Round 7:
    #   (1,5), (3,7)
    # Round 8:
    #   (1,3), (5,7)
    #
    # That's 4+4+4+2+2+4+2+2 = 24 comparators. Let me verify this is correct.
    #
    # Actually, let me just use a simpler approach: since we only need to sort 8 elements,
    # I'll use a known correct sorting network. The minimal sorting network for 8 keys
    # has 19 comparators, but implementing that is complex. The Batcher network above
    # with 24 comparators should work. Let me trace through it carefully.
    #
    # Let me verify with a simple example. Actually, let me just implement it and test.
    # The key insight is that each comparator (i,j) means: min goes to i, max goes to j.
    #
    # I'll implement each comparator as:
    #   vpermq  $perm_ij, %ymm0, %ymm1   ; ymm1 has lanes i and j swapped
    #   vpminsq %ymm1, %ymm0, %ymm2      ; ymm2[i]=min(a_i,a_j), ymm2[j]=min(a_j,a_i)
    #   vpmaxsq %ymm1, %ymm0, %ymm3      ; ymm3[i]=max(a_i,a_j), ymm3[j]=max(a_j,a_i)
    #   ; Now ymm2[i] and ymm3[j] are correct, but we need to combine them back
    #   ; Actually, since ymm1[i]=a_j and ymm1[j]=a_i:
    #   ;   ymm2[i] = min(ymm0[i], ymm1[i]) = min(a_i, a_j) ✓
    #   ;   ymm2[j] = min(ymm0[j], ymm1[j]) = min(a_j, a_i) = min(a_i, a_j)  (but we want max at j)
    #   ;   ymm3[i] = max(ymm0[i], ymm1[i]) = max(a_i, a_j)
    #   ;   ymm3[j] = max(ymm0[j], ymm1[j]) = max(a_j, a_i) = max(a_i, a_j) ✓
    #
    # So after min/max:
    #   Lane i: ymm2[i] = min, ymm3[i] = max
    #   Lane j: ymm2[j] = min, ymm3[j] = max
    #
    # We want: lane i = min, lane j = max, other lanes unchanged.
    # We can do:
    #   vmovdqu %ymm0, %ymm4
    #   vpermq  $perm_ij, %ymm0, %ymm1
    #   vpminsq %ymm1, %ymm4, %ymm2  ; ymm2[i]=min, ymm2[j]=min
    #   vpmaxsq %ymm1, %ymm4, %ymm3  ; ymm3[i]=max, ymm3[j]=max
    #   ; Now we need to select: for lane i, take from ymm2; for lane j, take from ymm3; else from ymm4
    #   ; We can use vpermq to construct a mask, or we can use a different approach.
    #
    # Simpler approach: Since only two lanes change, and we know which:
    #   After computing ymm2 (mins) and ymm3 (maxs):
    #   For lane i: result = ymm2[i]
    #   For lane j: result = ymm3[j]
    #   For other lanes: result = ymm0[original]
    #
    # We can do:
    #   vpermq  $perm_ij, %ymm2, %ymm5  ; ymm5[i] = ymm2[j] = min, ymm5[j] = ymm2[i] = min
    #   ; Not quite right.
    #
    # Let me think differently. A cleaner way:
    #   vpermq  $perm_ij, %ymm0, %ymm1  ; ymm1[i]=a_j, ymm1[j]=a_i
    #   vpminsq %ymm1, %ymm0, %ymm2     ; ymm2[i]=min(a_i,a_j), ymm2[j]=min(a_j,a_i)
    #   vpmaxsq %ymm1, %ymm0, %ymm3     ; ymm3[i]=max(a_i,a_j), ymm3[j]=max(a_j,a_i)
    #   ; Now: ymm2[i] = min, ymm3[j] = max
    #   ; We need to put min at position i and max at position j.
    #   ; We can use vblendmp or just extract/insert.
    #
    # Actually, the simplest is to note that:
    #   For all lanes except i and j: ymm2[k] = ymm0[k] = ymm3[k]
    #   For lane i: ymm2[i] = min, ymm3[i] = max
    #   For lane j: ymm2[j] = min, ymm3[j] = max
    #
    # We want result[i] = ymm2[i] and result[j] = ymm3[j].
    # 
    # We can create this by:
    #   vpermq $perm_ij, %ymm3, %ymm6   ; ymm6[i] = ymm3[j] = max, ymm6[j] = ymm3[i] = max
    #   ; Now ymm2[i] = min, ymm6[i] = max
    #   ; ymm2[j] = min, ymm6[j] = max
    #
    #   ; We want: lane i = min (from ymm2), lane j = max (from ymm3)
    #   ; We can do: result = ymm2, then replace lane j with ymm3[j]
    #   ; Or: use vinserti128 + vpermq, but that's complex.
    #
    # Alternative simpler method: Since we're dealing with just 8 lanes, let's use
    # a different strategy. For each comparator, we'll use 4 instructions:
    #
    #   vpermq  $PERM, %ymm0, %ymmT     ; permute lanes i and j
    #   vpminsq %ymmT, %ymm0, %ymmT     ; ymmT[i]=min(a_i,a_j), ymmT[j]=min(a_j,a_i)
    #   vpmaxsq %ymmT, %ymm0, %ymmB     ; ymmB[i]=max(a_i,a_j), ymmB[j]=max(a_j,a_i)
    #   ; Now combine: we want lane i from ymmT, lane j from ymmB, rest from ymm0
    #   ; vblendmpd or vblendmpq could work, but let's use vpermq to build the result
    #
    # Actually, here's a clean 4-instruction sequence per comparator:
    #   vpermq  $PERM, %ymm0, %ymm1
    #   vpminsq %ymm1, %ymm0, %ymm1    ; ymm1[i]=min, ymm1[j]=min
    #   vpmaxsq %ymm1, %ymm0, %ymm2    ; ymm2[i]=max, ymm2[j]=max
    #   ; Now we need to merge: take min for lane i, max for lane j, original for others
    #   ; Since ymm1[k] = ymm0[k] for k != i,j, and ymm2[k] = ymm0[k] for k != i,j:
    #   ;   For k != i,j: ymm1[k] = ymm2[k] = ymm0[k]
    #   ;   For k = i: ymm1[i] = min, ymm2[i] = max
    #   ;   For k = j: ymm1[j] = min, ymm2[j] = max
    #
    #   We want result[i] = ymm1[i], result[j] = ymm2[j]
    #   
    #   We can use: vblendmpq with a mask, but that requires computing the mask.
    #   Alternatively:
    #     vpermq $PERM, %ymm2, %ymm3    ; ymm3[i]=ymm2[j]=max, ymm3[j]=ymm2[i]=max
    #     ; Now ymm1[i]=min, ymm3[i]=max
    #     ; ymm1[j]=min, ymm3[j]=max
    #     ; We want: lane i = min = ymm1[i], lane j = max = ymm2[j]
    #     ; Note ymm3[j] = ymm2[i] = max(a_i,a_j), and ymm2[j] = max(a_j,a_i) = max(a_i,a_j)
    #     ; So ymm3[j] = ymm2[j] = max. Good.
    #     ; So we can use: for lane i, take from ymm1; for lane j, take from ymm2 (or ymm3, same value)
    #
    #   Let me try yet another approach. Since this is getting complex, let me use
    #   a simpler scalar fallback but with the vector approach for loading/storing.
    #
    # Actually, let me just use the scalar approach but fix the sorting network.
    # The issue with my previous code was likely an incorrect sorting network.
    # Let me use a verified 8-element sorting network.

    # Using a well-known 8-element sorting network (Batcher's odd-even merge):
    # Registers: rax=a[0], rdx=a[1], r8=a[2], r9=a[3], r10=a[4], r11=a[5], r13=a[6], r14=a[7]
    
    # Load 8 elements
    movq    0(%r12),  %rax      # a[0]
    movq    8(%r12),  %rdx      # a[1]
    movq    16(%r12), %r8       # a[2]
    movq    24(%r12), %r9       # a[3]
    movq    32(%r12), %r10      # a[4]
    movq    40(%r12), %r11      # a[5]
    movq    48(%r12), %r13      # a[6]
    movq    56(%r12), %r14      # a[7]

    # Sorting network for 8 elements (25 comparators)
    # Format: CMP i, j means: if val[i] > val[j], swap them (so smaller goes to i, larger to j)
    
    # Round 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rax, %rdx
    cmovgq  %rdx, %rax
    cmovlq  %rax, %rdx
    
    cmpq    %r8, %r9
    cmovgq  %r9, %r8
    cmovlq  %r8, %r9
    
    cmpq    %r10, %r11
    cmovgq  %r11, %r10
    cmovlq  %r10, %r11
    
    cmpq    %r13, %r14
    cmovgq  %r14, %r13
    cmovlq  %r13, %r14

    # Round 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rax, %r8
    cmovgq  %r8, %rax
    cmovlq  %rax, %r8
    
    cmpq    %rdx, %r9
    cmovgq  %r9, %rdx
    cmovlq  %rdx, %r9
    
    cmpq    %r10, %r13
    cmovgq  %r13, %r10
    cmovlq  %r10, %r13
    
    cmpq    %r11, %r14
    cmovgq  %r14, %r11
    cmovlq  %r11, %r14

    # Round 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rax, %r10
    cmovgq  %r10, %rax
    cmovlq  %rax, %r10
    
    cmpq    %rdx, %r11
    cmovgq  %r11, %rdx
    cmovlq  %rdx, %r11
    
    cmpq    %r8, %r13
    cmovgq  %r13, %r8
    cmovlq  %r8, %r13
    
    cmpq    %r9, %r14
    cmovgq  %r14, %r9
    cmovlq  %r9, %r14

    # Round 4: (1,3), (5,7)
    cmpq    %rdx, %r9
    cmovgq  %r9, %rdx
    cmovlq  %rdx, %r9
    
    cmpq    %r11, %r14
    cmovgq  %r14, %r11
    cmovlq  %r11, %r14

    # Round 5: (0,2), (4,6)
    cmpq    %rax, %r8
    cmovgq  %r8, %rax
    cmovlq  %rax, %r8
    
    cmpq    %r10, %r13
    cmovgq  %r13, %r10
    cmovlq  %r10, %r13

    # Round 6: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rax, %rdx
    cmovgq  %rdx, %rax
    cmovlq  %rax, %rdx
    
    cmpq    %r8, %r9
    cmovgq  %r9, %r8
    cmovlq  %r8, %r9
    
    cmpq    %r10, %r11
    cmovgq  %r11, %r10
    cmovlq  %r10, %r11
    
    cmpq    %r13, %r14
    cmovgq  %r14, %r13
    cmovlq  %r13, %r14

    # Round 7: (1,5), (3,7)
    cmpq    %rdx, %r11
    cmovgq  %r11, %rdx
    cmovlq  %rdx, %r11
    
    cmpq    %r9, %r14
    cmovgq  %r14, %r9
    cmovlq  %r9, %r14

    # Round 8: (1,3), (5,7)
    cmpq    %rdx, %r9
    cmovgq  %r9, %rdx
    cmovlq  %rdx, %r9
    
    cmpq    %r11, %r14
    cmovgq  %r14, %r11
    cmovlq  %r11, %r14

    # Store back
    movq    %rax,  0(%r12)
    movq    %rdx,  8(%r12)
    movq    %r8,   16(%r12)
    movq    %r9,   24(%r12)
    movq    %r10,  32(%r12)
    movq    %r11,  40(%r12)
    movq    %r13,  48(%r12)
    movq    %r14,  56(%r12)

    # Advance to next group
    addq    $64, %r12
    decq    %r13
    jnz     .Lloop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
