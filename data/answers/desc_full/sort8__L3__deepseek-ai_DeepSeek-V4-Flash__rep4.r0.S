    .text
    .globl sort8

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
    # We assume n is positive multiple of 8
    # and that we can use AVX2 instructions.

    # We'll process groups of 8 longs (64 bytes each).
    # For each group, use a sorting network with 8 elements.

    # Save callee-saved regs we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rbx = pointer to current group
    mov %rsi, %rbx
    # rcx = number of groups (n/8)
    mov %rdi, %rcx
    shr $3, %rcx          # divide by 8

    # Loop over each group
.Lloop_group:
    test %rcx,%rcx
    jz .Ldone

    # Load the 8 long values into ymm0..ymm7 (we'll use all 8)
    vmovdqu 0(%rbx), %ymm0   # elements 0-3 (as 4-long)
    vmovdqu 32(%rbx), %ymm1  # elements 4-7

    # We'll use a sorting network for 8 elements.
    # Each ymm contains 4 longs. We'll compare and swap within and between.

    # Step 1: sort each pair of adjacent (0,1),(2,3),(4,5),(6,7) 
    # We can do that with min/max on ymm lanes.

    # For first 4 elements (ymm0): we want to sort 0<1 and 2<3.
    # Use shuffle to get odd/even lanes.
    vpermq $0xD8, %ymm0, %ymm2   # ymm2 = [0,2,1,3] (shuffle: 0,2,1,3) 
    # Actually ymm has 4 lanes of 64-bit. vpermq with immediate does lane permutation.
    # For sorting pairs, we want to compare lane0<lane1, lane2<lane3.
    vpermq $0x4E, %ymm0, %ymm3   # [1,0,3,2] - swap adjacent pairs
    vpminq %ymm3, %ymm0, %ymm4   # min of each pair
    vpmaxq %ymm3, %ymm0, %ymm5   # max of each pair
    # Now put back min/max accordingly: for pair (0,1) we want min at pos0, max at pos1.
    # vpermq to reassemble: [min0, max0, min1, max1]
    # We have min in lanes 0,2 (from min of 0-1,2-3) and max in lanes 1,3.
    vpermq $0xD8, %ymm4, %ymm4   # not needed? Actually let's do differently:
    # Easier: use vpblendd to combine.
    # Let's use a standard network.

    # A simpler approach: use 64-bit compare and swap with vpminq/vpmaxq
    # But careful with lane order.

    # We will use a known 8-element sorting network (Batcher odd-even mergesort)
    # For 8 elements, 19 compare-swaps in fixed pattern.

    # Since each ymm has 4 longs, we'll do compare-swaps between lanes across ymm.

    # Let's store input in ymm0 and ymm1 (0..3 and 4..7)

    # Compare (0,1), (2,3), (4,5), (6,7) — intra-lane pairs.
    # We'll do them with min/max and shuffling.

    # (0,1): lane0 vs lane1
    vpermq $0x4E, %ymm0, %ymm2   # swap lanes 0<->1, 2<->3 -> ymm2 = [1,0,3,2]
    vpminq %ymm2, %ymm0, %ymm3   # min: [min(0,1), min(1,0)?? actually lane-wise]
    # vpminq does lane-wise min. So min(0,1) in lane0, min(1,0) in lane1 -> same min. 
    # We need to blend to put min in lane0, max in lane1.
    vpmaxq %ymm2, %ymm0, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0   # blend: low 32 bits of each 64? Actually pblendd works on 32-bit lanes.
    # But we want 64-bit blend: use vpblendq (AVX2) or use vpermq.
    # Let's use vpblendq (AVX2 has vpblendq with immediate).
    vpblendq $0x55, %ymm4, %ymm3, %ymm0   # 0x55 = 01010101 -> for each 128-bit? Actually blend granularity is 128-bit for vpblendq.
    # Better: do 64-bit blend using vblendpd? That's FP.

    # Given complexity, perhaps easier to use scalar compare-swaps? But we are allowed AVX2.
    # Let's use a known pattern with ymm registers: we can use vpermd to rearrange.

    # Since we only need correctness, we can implement a straightforward sorting network using
    # vpminq/vpmaxq and vpermq to place results correctly.

    # Let me outline a clearer path:
    # For each group, we'll do the following compares:
    # Step 1: sort (1,2), (3,4), (5,6)
    # Step 2: sort (0,2), (1,3), (4,6), (5,7)
    # Step 3: sort (2,4), (3,5)
    # Step 4: sort (0,4), (1,5), (2,6), (3,7)
    # Step 5: sort (1,2), (3,4), (5,6)
    # Step 6: sort (1,3), (2,5), (4,6)
    # Step 7: sort (2,3), (4,5)
    # Step 8: sort (1,4), (3,6)
    # Step 9: sort (2,4), (3,5)
    # Step 10: sort (3,4)

    # But that's the full network. Actually the classic odd-even mergesort network for 8 uses:
    # (1,2),(3,4),(5,6)
    # (0,2),(1,3),(4,6),(5,7)
    # (2,4),(3,5)
    # (0,4),(1,5),(2,6),(3,7)
    # (1,2),(3,4),(5,6)
    # (1,3),(2,5),(4,6)
    # (2,3),(4,5)
    # (1,4),(3,6)
    # (2,4),(3,5)
    # (3,4)
    # But that's many steps.

    # Simpler: Use 8 separate 64-bit values in 8 ymm registers? No, each ymm holds 2 longs? Actually AVX2 has 256-bit, holds 4 longs.
    # We can put all 8 into 2 ymm registers (each holds 4). Let's treat each ymm as vector of 4 longs.

    # We'll implement a full sorting network using min/max and shuffling, but it's lengthy.

    # To keep it manageable, we can use an alternative: since n is multiple of 8, we could
    # load 4 longs, sort them, then the next 4, then merge? But merge of two sorted lists of 4
    # into sorted 8 can be done with compares, but still complex.

    # Given the instruction, we can use a simple insertion sort on each group, but that would be scalar and slower.
    # But it's acceptable for correctness. Let's just do an insertion sort per group using 64-bit registers.

    # That might be simpler and still within constraints. We'll use scalar compare and swap.

    # We'll do insertion sort on 8 elements.

    # But we have to avoid calling functions, and we can use vector registers for speed.
    # Given the problem says "may use SSE2, AVX and AVX2", it doesn't force us.

    # Let's implement a simple insertion sort per group.

    # For each group of 8: 
    # for i from 1 to 7, insert a[i] into sorted a[0..i-1].

    # Since we have 8 elements, we'll just do that scalar.

    # This is simpler and correct.

    # So we loop over groups.

    # For each group, we'll copy the 8 longs into stack? No, we'll work in place.

    # But we are restricted not to call other functions, so fine.

    # Let's do that.

    # We'll have rbx = base pointer to group.
    # r8 = index i (1 to 7)
    # r9 = key

    # So for each group:
    #   for i=1..7:
    #      key = a[i]
    #      j = i-1
    #      while j>=0 and a[j] > key:
    #           a[j+1] = a[j]
    #           j--
    #      a[j+1] = key

    # We'll need to compare 64-bit signed.

    # Implementation:

    # We'll have rcx = number of groups (n/8)
    # rbx = pointer to current group start

    # Loop over groups:

.Lgroup_loop:
    test %rcx, %rcx
    jz .Ldone

    # Insertion sort on rbx[0..7]
    movl $1, %r8d          # i = 1
.Li_loop:
    cmpl $8, %r8d
    jge .Lnext_group

    # load key = a[i]
    movq (%rbx,%r8,8), %r9   # r9 = a[i]

    # j = i-1
    mov %r8, %r10
    dec %r10                 # j = i-1

.Lwhile:
    # check j >= 0
    test %r10, %r10
    js .Linsert_done

    # load a[j]
    movq (%rbx,%r10,8), %r11
    # compare a[j] > key ?
    cmp %r9, %r11
    jle .Linsert_done       # if a[j] <= key, done

    # shift a[j] to a[j+1]
    movq %r11, 8(%rbx,%r10,8)
    dec %r10
    jmp .Lwhile

.Linsert_done:
    # store key at a[j+1]
    movq %r9, 8(%rbx,%r10,8)

    inc %r8
    jmp .Li_loop

.Lnext_group:
    add $64, %rbx           # next group (8*8=64 bytes)
    dec %rcx
    jmp .Lgroup_loop

.Ldone:
    # restore callee-saved regs
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
