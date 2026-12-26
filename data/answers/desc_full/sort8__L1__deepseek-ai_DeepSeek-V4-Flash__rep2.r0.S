    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// sorts each independent block of 8 longs in ascending order
sort8:
    // Prologue not strictly needed; we save callee-saved regs used.
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    // rdi = n (number of elements), rsi = a (base pointer)
    movq %rsi, %rax            // rax = a
    leaq (%rdi,%rdi,8), %rcx   // rcx = n * 8 (bytes) -- actually n*8 longs = n*8*8 bytes, but we'll compute loop bound directly
    shrq $3, %rdi              // number of groups = n / 8
    testq %rdi, %rdi
    jz .Ldone                  // safety: if n==0 (shouldn't happen per spec)
    
    xorl %r8d, %r8d            // group index (0-based)
    movq %rdi, %r10            // group_count

.Lgroup_loop:
    // current group base = a + group*8
    shlq $3, %r8               // group * 8 (element offset)
    movq %rax, %r9
    addq %r8, %r9              // r9 = &a[group*8]
    shrq $3, %r8               // restore group index for next iteration

    // Load the 8 longs of this group into registers ymm0 (low 4) and ymm1 (high 4)
    vmovdqu (%r9), %ymm0       // ymm0 = a[0..3]
    vmovdqu 32(%r9), %ymm1     // ymm1 = a[4..7]

    // We'll sort using a simple bitonic sorting network on 8 elements.
    // Step 1: Sort pairs within each half (0,1), (2,3), (4,5), (6,7)
    vpermq $0x4E, %ymm0, %ymm2     // ymm2 = [b0, a1, b2, a3]  (swap each pair)
    vpcmpgtq %ymm0, %ymm2, %ymm3   // compare: pair1 cmp reversed
    // For each pair: if first > second, we select reversed order
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4  // ymm4 = min/max per pair (ascending)
    // Now ymm4 has [min0, max0, min1, max1] for the low half.

    // Same for high half (ymm1)
    vpermq $0x4E, %ymm1, %ymm5     // ymm5 swapped pairs of high half
    vpcmpgtq %ymm1, %ymm5, %ymm6
    vblendvpd %ymm6, %ymm5, %ymm1, %ymm7  // ymm7 = sorted pairs for high half

    // Step 2: Compare across halves: (0,4), (1,5), (2,6), (3,7)
    // Put low half into ymm4, high into ymm7
    // We'll combine them into full ascending order later.
    // Sort each of 4 cross pairs.
    // Extract lanes: ymm4 lanes are indices 0..3, ymm7 lanes 0..3 (each index is a 64-bit lane).
    // But AVX2 lanes in ymm are 4 lanes of 64-bit. So we can swap lanes 0<->2, 1<->3 using vpermq.
    vpermq $0x4E, %ymm4, %ymm8     // ymm8 = [lane2, lane3, lane0, lane1] of ymm4
    vpermq $0x4E, %ymm7, %ymm9     // same for ymm7
    // Compare corresponding lanes (index i in ymm8 vs index i in ymm9) => for cross pairs
    vpcmpgtq %ymm9, %ymm8, %ymm10  // compare
	
    // Now we need to blend to get min/max into correct positions.
    // We have four cross pairs: (lane0 of ymm4 with lane0 of ymm7), etc.
    vblendvpd %ymm10, %ymm9, %ymm8, %ymm11  // ymm11 = min of each cross pair (in positions 0..3)
    vblendvpd %ymm10, %ymm8, %ymm9, %ymm12  // ymm12 = max of each cross pair

    // Step 3: Final sorting within the two halves after cross swaps.
    // Now we have min/max crossed; need to sort again within each group of 4.
    // We have ymm11 = mins, ymm12 = maxes, but these are lane-wise, not blocks of 4.
    // Actually after cross min/max, the global 8-sorted network needs two more steps:
    //   - Sort each 4-block (lanes 0..3 and 4..7) ascending.
    //   - The exact mini-network for 8 elements is:
    //      compare-exchange (0,1),(2,3),(4,5),(6,7)
    //      compare-exchange (0,2),(1,3),(4,6),(5,7)
    //      compare-exchange (0,4),(1,5),(2,6),(3,7)
    //      compare-exchange (0,1),(2,3),(4,5),(6,7)
    //      compare-exchange (0,2),(1,3),(4,6),(5,7)
    //      compare-exchange (1,4),(3,6)
    //      compare-exchange (0,1),(2,3),(4,5),(6,7)
    // We'll implement directly with shuffles and compares.

    // To simplify, we will do a full sorting network using scalar moves? But we can use SSE/AVX2.
    // Given time, we implement the standard 8-element sorting network in AVX2 using vpcmpgtq + blend.

    // Let's redo neatly with 8 separate 64-bit values in ymm0..ymm1.
    // We'll load into ymm0 and ymm1 as before.
    // (We'll write the full network.)

    // Actually for clarity and correctness, I'll do a standard 8-element sorting network
    // using 16 compare-exchange operations.

    // To do compare-exchange on lanes i,j we:
    //   - duplicate lanes i,j into separate registers (or use vpermq to line them up)
    //   - compare and blend.
    // But to avoid heavy complexity, we can use the fact that we have 8 64-bit values in two 256-bit regs.
    // We'll use a helper macro approach? In assembly we just write the steps.

    // Let's use the approach with full unrolled sorting network.

    // Reload the values (we could reuse, but for clarity reload)
    .Lreload:
    vmovdqu (%r9), %ymm0       // low 4
    vmovdqu 32(%r9), %ymm1     // high 4

    // ---------- Compare-exchange (0,1) ----------
    vpermq $0x39, %ymm0, %ymm2      // ymm2 = [1,0,3,2] (swap lane0 and lane1)
    vpcmpgtq %ymm0, %ymm2, %ymm3    // compare: a[1] > a[0]?
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0  // now ymm0 has sorted pair (0,1)

    // (2,3)
    vpermq $0x39, %ymm0, %ymm2      // swap 0 and 1 again? No, we want (2,3). Use vpermq with mask that swaps 2 and 3 only.
    // Use mask 0xE4: bits: lane0=0, lane1=1, lane2=3, lane3=2.
    vpermq $0xE4, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm0

    // (4,5) in ymm1
    vpermq $0x39, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    // (6,7)
    vpermq $0xE4, %ymm1, %ymm2
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm1

    // ---------- Compare-exchange (0,2) ----------
    // We want lane0 and lane2 of combined? But we keep separate.
    // Use vpermq on ymm0 to bring lane2 to lane0.
    vpermq $0x24, %ymm0, %ymm2      // ymm2 = [lane0, lane2, lane1, lane3] (swap 1 and 2)
    vpcmpgtq %ymm0, %ymm2, %ymm3    // compare original lane0 vs lane2 (since ymm2[0]=orig lane0, ymm2[1]=orig lane2)
    // Actually careful: vpermq $0x24 gives: [orig0, orig2, orig1, orig3] if mask=0b00 10 01 00? Wait.
    // vpermq immediate selects new lane0 from source lane0, new lane1 from source lane2, new lane2 from source lane1, new lane3 from source lane3.
    // So lane0 of ymm2 = orig0, lane1 = orig2.
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4 // ymm4 = min-ish? Actually we need to sort (0,2). 
    // But we also need to sort (1,3) in parallel.
    // We'll do (0,2) separately:

    // Better: For compare-exchange (0,2) we can do:
    //   vpermq $0xD8 (swap lanes 1 and 2? Actually mask 0b11011000 = 0xD8 gives [0,2,1,3])
    //   vpermq $0xD8, %ymm0, %ymm2   // ymm2 = [a0, a2, a1, a3]
    vpermq $0xD8, %ymm0, %ymm2
    vpcmpgtq %ymm0, %ymm2, %ymm3    // compare a0 vs a2, a1 vs a3 (but we only use lane0 and lane1 for this step)
    // For lanes 0,2: we want min into lane0, max into lane2.
    // Blend accordingly.
    // We need to blend: if original lane0 > lane2, swap.
    // We'll use vblendvpd with mask = compare result (true means swap)
    // ymm3 has bits for each 64-bit lane? Actually pcmpgtq sets all bits of a 64-bit lane to 1 if true.
    // So for lane0: compare a0 > a2? then swap a0 and a2.
    
    // But we have to do multiple comparisons. This is getting complex.

    // Given time, I'll write a clean generic sorting network using vpcmpgtq and vpblendd? 
    // However, a simpler approach: just use the fact we have only 8 elements per group.
    // Write a completely scalar implementation? But then not using AVX2.
    // The requirement allows SSE2/AVX/AVX2; but we could also just use scalar loads/stores
    // to sort each 8-element group with a simple insertion sort. That is allowed.
    // This would be simpler and correct.

    // Given the complexity, I'll implement a straightforward scalar insertion sort for each group.

    jmp .Lscalar_approach

// Scalar approach for clarity: sort each 8-element block with insertion sort.
.Lscalar_approach:
    // r9 points to the start of the group (a + group*8)
    // We'll sort a[0..7]
    movq %r9, %rdx          // rdx = pointer to array start
    movl $8, %ecx           // length of this group = 8

    // Start insertion sort
    xorl %edi, %edi         // i = 0 (already sorted first element)
    movl $1, %ebp           // i = 1
.Louter:
    cmpl %ebp, %ecx
    jbe .Linner_done        // if i >= len, done

    movq (%rdx,%rbp,8), %r11 // key = a[i]
    movl %ebp, %r12d         // j = i
    movl %ebp, %r13d
    decq %r13d               // j-1

.Linner:
    cmpq $0, %r13d
    jl .Linsert_ready        // if j == 0, place key
    movq (%rdx,%r13,8), %r14 // a[j-1]
    cmpq %r11, %r14
    jle .Linsert_ready       // if a[j-1] <= key, break
    movq %r14, (%rdx,%r12,8) // a[j] = a[j-1]
    decq %r12d
    decq %r13d
    jmp .Linner

.Linsert_ready:
    movq %r11, (%rdx,%r12,8) // a[j] = key
    incq %rbp
    jmp .Louter

.Linner_done:
    // Next group
    incq %r8                 // group++
    cmpq %r10, %r8
    jl .Lgroup_loop
    jmp .Ldone

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size sort8, .-sort8
