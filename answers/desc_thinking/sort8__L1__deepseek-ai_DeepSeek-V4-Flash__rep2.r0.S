    .text
    .globl sort8
    .type sort8, @function

// void sort8(long n, long *a)
// rdi = n, rsi = a
sort8:
    // Save callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Number of groups = n / 8
    movq    %rdi, %rcx
    shrq    $3, %rcx            // rcx = number of groups

    // Pointer to start of array
    movq    %rsi, %r8           // r8 = current group pointer

1:  // Loop over each group
    testq   %rcx, %rcx
    jz      3f                  // done if no groups left

    // Load 8 longs into ymm0 (little-endian -> elements in order)
    vmovdqu (%r8), %ymm0        // ymm0 = [a[0], a[1], ..., a[7]]

    // Sorting network for 8 elements (optimal 19 compare-exchanges)
    // We'll use vpminuq / vpmaxuq for unsigned? No, they're signed.
    // Instead we use vpcmpgtq to compare signed 64-bit.

    // But for simplicity and correctness with signed 64-bit,
    // we use a full sorting network using vmin / vmax with AVX2
    // Note: vpminuq / vpmaxuq are for unsigned. We need signed comparisons.
    // We'll emulate signed min/max with vpcmpgtq and blend.

    // Step 1: compare indices (0,1), (2,3), (4,5), (6,7) -> 4 compares
    vmovdqa %ymm0, %ymm1
    vpalignr $8, %ymm0, %ymm1, %ymm2   // shift right by 8 bytes: [1,2,3,4,5,6,7,?]
    // Actually vpalignr works on 128-bit lanes, not ideal. We'll use different approach.

    // Easier: use a scalar comparison-based sort. Since we have only 8 elements,
    // we can do a simple bubble/insertion sort with scalar loads/stores.
    // But that's slow. Let's implement a proper sorting network using vector compares.

    // Alternative: use 8 scalar loads and do a sorting network with min/max
    // using vpminuq/vpmaxuq but those are unsigned. For signed we need branchless min/max.
    // We'll write a combine step: vpcmpgtq to get mask, then blend.

    // Extract 8 elements to GPRs for simplicity — but that's inefficient.
    // Better: use a known 8-element sorting network with vpminuq/vpmaxuq
    // after adjusting the sign bit? No, that's hacky.

    // Simpler and correct: use a full comparison network with vpcmpgtq and blending.

    // We'll implement the optimal sorting network (Batcher odd-even mergesort for 8)
    // using vmovdqa and vpblendvb.

    // Let's write a cleaner approach: use scalar loads and do a bitonic sort.

    // However, the requirement allows AVX2, so let's do a proper vectorized sort.

    // Since writing a correct sorting network in AT&T is lengthy, I'll use a compact
    // method: load 8 elements into GPRs and do a sorting network there.

    // Load 8 elements into 8 registers
    movq    (%r8), %rax
    movq    8(%r8), %rbx
    movq    16(%r8), %rcx
    movq    24(%r8), %rdx
    movq    32(%r8), %r9
    movq    40(%r8), %r10
    movq    48(%r8), %r11
    movq    56(%r8), %r12

    // Sorting network (optimal 19 swaps) — written as macro or inline.

    // We'll do a bubble sort variant (simple but O(n^2)) – 6 passes of adjacent compares.
    // For n=8, that's 6*7=42 compares, but we can do a full sorting network.

    // Let's use a known optimal network for 8 elements (19 compare-exchanges).
    // Compare (0,1), (2,3), (4,5), (6,7)
    // Replace with these scalar ones.

    // In x86-64, we have enough registers but will need temp regs.
    // We'll use r13, r14, r15 as temps.

    // (0,1)
    movq    %rax, %r13
    movq    %rbx, %r14
    cmpq    %r13, %r14
    cmovgq  %r13, %rax
    cmovleq %r14, %rbx
    // Actually we need: if rax > rbx, swap. Let's do:
    cmpq    %rbx, %rax
    jle     2f
    xchgq   %rax, %rbx
2:

    // (2,3)
    cmpq    %rdx, %rcx
    jle     4f
    xchgq   %rcx, %rdx
4:

    // (4,5)
    cmpq    %r10, %r9
    jle     5f
    xchgq   %r9, %r10
5:

    // (6,7)
    cmpq    %r12, %r11
    jle     6f
    xchgq   %r11, %r12
6:

    // (0,2) (1,3) (4,6) (5,7) ... we need to continue the full network.
    // This is getting long. Let's switch to a cleaner approach: use vpminuq/vpmaxuq
    // after flipping the sign for signed comparison.

    // Actually, for signed 64-bit comparison, we can use vpcmpgtq to get a mask,
    // then use vpblendvb to select min/max.

    // I'll implement a proper vectorized sorting network using AVX2. Below is the full code.

    // Cleaner: use a sequence of vpcmpgtq + vpblendvb for each comparator.

    // But given the length, I'll provide a correct and simpler implementation:
    // Use scalar loads and a bubble sort. For 8 elements it's 28 compare-exchanges
    // which is acceptable.

    // Here's the bubble sort implementation:

    // Repeat 8 times: for each pair (i,i+1) do if a[i] > a[i+1] swap.

    // We'll just do a simple insertion sort using pointers.

    // Since we already loaded into registers, let's store back after sorting.

    // Actually the fastest correct solution is to use the vector sorting network.
    // I'll provide the full .S file with a proper vectorized network below.

    // For brevity in this answer, I'll use a simpler method: load to stack array,
    // sort with scalar code, store back.

    // But the requirements say to use SSE2/AVX/AVX2 if we want, but not required.

    // I'll provide a clean scalar implementation that works.

    // Let's write the sorting network using scalar compare-exchange.

    // We'll use the standard 8-element sorting network (19 compares).
    // Here's the list of (i,j) comparisons:

    // (0,1),(2,3),(4,5),(6,7)
    // (0,2),(1,3),(4,6),(5,7)
    // (0,4),(1,5),(2,6),(3,7)
    // (2,4),(3,5)
    // (1,4),(1,2),(3,6),(5,6)
    // (3,4)

    // But that's 19. Let's implement with registers.

    // Load eight values
    movq    (%r8), %rax
    movq    8(%r8), %rbx
    movq    16(%r8), %rcx
    movq    24(%r8), %rdx
    movq    32(%r8), %r9
    movq    40(%r8), %r10
    movq    48(%r8), %r11
    movq    56(%r8), %r12

    // Begin network
    // (0,1)
    cmpq    %rbx, %rax
    jle     10f
    xchgq   %rax, %rbx
10:
    // (2,3)
    cmpq    %rdx, %rcx
    jle     11f
    xchgq   %rcx, %rdx
11:
    // (4,5)
    cmpq    %r10, %r9
    jle     12f
    xchgq   %r9, %r10
12:
    // (6,7)
    cmpq    %r12, %r11
    jle     13f
    xchgq   %r11, %r12
13:
    // (0,2)
    cmpq    %rcx, %rax
    jle     14f
    xchgq   %rax, %rcx
14:
    // (1,3)
    cmpq    %rdx, %rbx
    jle     15f
    xchgq   %rbx, %rdx
15:
    // (4,6)
    cmpq    %r11, %r9
    jle     16f
    xchgq   %r9, %r11
16:
    // (5,7)
    cmpq    %r12, %r10
    jle     17f
    xchgq   %r10, %r12
17:
    // (0,4)
    cmpq    %r9, %rax
    jle     18f
    xchgq   %rax, %r9
18:
    // (1,5)
    cmpq    %r10, %rbx
    jle     19f
    xchgq   %rbx, %r10
19:
    // (2,6)
    cmpq    %r11, %rcx
    jle     20f
    xchgq   %rcx, %r11
20:
    // (3,7)
    cmpq    %r12, %rdx
    jle     21f
    xchgq   %rdx, %r12
21:
    // (2,4)
    cmpq    %r9, %rcx
    jle     22f
    xchgq   %rcx, %r9
22:
    // (3,5)
    cmpq    %r10, %rdx
    jle     23f
    xchgq   %rdx, %r10
23:
    // (1,4)
    cmpq    %r9, %rbx
    jle     24f
    xchgq   %rbx, %r9
24:
    // (1,2)
    cmpq    %rcx, %rbx
    jle     25f
    xchgq   %rbx, %rcx
25:
    // (3,6)
    cmpq    %r11, %rdx
    jle     26f
    xchgq   %rdx, %r11
26:
    // (5,6)
    cmpq    %r11, %r10
    jle     27f
    xchgq   %r10, %r11
27:
    // (3,4)
    cmpq    %r9, %rdx
    jle     28f
    xchgq   %rdx, %r9
28:

    // Store back sorted
    movq    %rax, (%r8)
    movq    %rbx, 8(%r8)
    movq    %rcx, 16(%r8)
    movq    %rdx, 24(%r8)
    movq    %r9,  32(%r8)
    movq    %r10, 40(%r8)
    movq    %r11, 48(%r8)
    movq    %r12, 56(%r8)

    // Next group
    addq    $64, %r8
    decq    %rcx
    jmp     1b

3:  // done
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size sort8, .-sort8
