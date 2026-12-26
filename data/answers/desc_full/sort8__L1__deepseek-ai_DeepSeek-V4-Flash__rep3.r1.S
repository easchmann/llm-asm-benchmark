    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # process n/8 groups
    shrq    $3, %rdi              # rdi = number of groups
    xorl    %ecx, %ecx            # group index

.Lloop:
    # Load 8 elements into xmm0..xmm3 (each holds 2 longs)
    movdqu  (%rsi,%rcx,8), %xmm0   # elements 0,1
    movdqu  16(%rsi,%rcx,8), %xmm1 # elements 2,3
    movdqu  32(%rsi,%rcx,8), %xmm2 # elements 4,5
    movdqu  48(%rsi,%rcx,8), %xmm3 # elements 6,7

    # Sorting network for 8 x 64-bit values using SSE2 min/max on packed 64-bit
    # We'll use xmm4..xmm7 as temporaries

    # Step 0: compare (0,1)
    vpminuq %xmm1, %xmm0, %xmm4
    vpmaxuq %xmm0, %xmm1, %xmm5
    movdqa  %xmm4, %xmm0
    movdqa  %xmm5, %xmm1

    # Step 1: compare (2,3)
    vpminuq %xmm3, %xmm2, %xmm4
    vpmaxuq %xmm2, %xmm3, %xmm5
    movdqa  %xmm4, %xmm2
    movdqa  %xmm5, %xmm3

    # Step 2: compare (0,2)
    vpminuq %xmm2, %xmm0, %xmm4
    vpmaxuq %xmm0, %xmm2, %xmm5
    movdqa  %xmm4, %xmm0
    movdqa  %xmm5, %xmm2

    # Step 3: compare (1,3)
    vpminuq %xmm3, %xmm1, %xmm4
    vpmaxuq %xmm1, %xmm3, %xmm5
    movdqa  %xmm4, %xmm1
    movdqa  %xmm5, %xmm3

    # Step 4: compare (1,2)
    vpminuq %xmm2, %xmm1, %xmm4
    vpmaxuq %xmm1, %xmm2, %xmm5
    movdqa  %xmm4, %xmm1
    movdqa  %xmm5, %xmm2

    # At this point:
    # xmm0 = min(0,1,2,3) pair (sorted among 0..3)
    # xmm1 = second smallest pair
    # xmm2 = third smallest pair
    # xmm3 = max pair

    # Now do the same for elements 4..7 (xmm4..xmm7 would be needed, but we reuse)
    # Actually we need to process the second half. Let's copy current values and
    # do the same steps for the second half.

    # Save first half in xmm4,xmm5
    movdqa  %xmm0, %xmm4
    movdqa  %xmm1, %xmm5

    # Reload original second half (we destroyed xmm2,xmm3)
    movdqu  32(%rsi,%rcx,8), %xmm2   # elements 4,5
    movdqu  48(%rsi,%rcx,8), %xmm3   # elements 6,7

    # Step 5: compare (4,5)
    vpminuq %xmm3, %xmm2, %xmm0
    vpmaxuq %xmm2, %xmm3, %xmm1
    movdqa  %xmm0, %xmm2
    movdqa  %xmm1, %xmm3

    # Now xmm2 = sorted pair (4,5), xmm3 = sorted pair (6,7)

    # Step 6: compare (4,6)
    vpminuq %xmm3, %xmm2, %xmm0
    vpmaxuq %xmm2, %xmm3, %xmm1
    movdqa  %xmm0, %xmm2
    movdqa  %xmm1, %xmm3

    # Step 7: compare (5,7)
    # We need to swap elements within pairs. Use pshufd to swap.
    vpshufd $0x4e, %xmm3, %xmm0   # swap 64-bit lanes within xmm3
    vpminuq %xmm0, %xmm2, %xmm1
    vpmaxuq %xmm2, %xmm0, %xmm4
    movdqa  %xmm1, %xmm2
    movdqa  %xmm4, %xmm3

    # Now we have 4 sorted pairs:
    # xmm4, xmm5 = first half (elements 0..3) sorted
    # xmm2, xmm3 = second half (elements 4..7) sorted

    # Step 8: compare (0,4)
    vpminuq %xmm2, %xmm4, %xmm0
    vpmaxuq %xmm4, %xmm2, %xmm1
    movdqa  %xmm0, %xmm4
    movdqa  %xmm1, %xmm2

    # Step 9: compare (1,5)
    vpminuq %xmm3, %xmm5, %xmm0
    vpmaxuq %xmm5, %xmm3, %xmm1
    movdqa  %xmm0, %xmm5
    movdqa  %xmm1, %xmm3

    # Step 10: compare (2,6)
    vpminuq %xmm3, %xmm2, %xmm0
    vpmaxuq %xmm2, %xmm3, %xmm1
    movdqa  %xmm0, %xmm2
    movdqa  %xmm1, %xmm3

    # Step 11: compare (3,7)
    vpminuq %xmm3, %xmm5, %xmm0
    vpmaxuq %xmm5, %xmm3, %xmm1
    movdqa  %xmm0, %xmm5
    movdqa  %xmm1, %xmm3

    # Step 12: compare (2,4)
    vpminuq %xmm2, %xmm4, %xmm0
    vpmaxuq %xmm4, %xmm2, %xmm1
    movdqa  %xmm0, %xmm4
    movdqa  %xmm1, %xmm2

    # Step 13: compare (3,5)
    vpminuq %xmm3, %xmm5, %xmm0
    vpmaxuq %xmm5, %xmm3, %xmm1
    movdqa  %xmm0, %xmm5
    movdqa  %xmm1, %xmm3

    # Step 14: compare (1,2)
    vpminuq %xmm2, %xmm5, %xmm0
    vpmaxuq %xmm5, %xmm2, %xmm1
    movdqa  %xmm0, %xmm5
    movdqa  %xmm1, %xmm2

    # Step 15: compare (3,4)
    vpminuq %xmm4, %xmm3, %xmm0
    vpmaxuq %xmm3, %xmm4, %xmm1
    movdqa  %xmm0, %xmm3
    movdqa  %xmm1, %xmm4

    # Step 16: compare (5,6)
    vpminuq %xmm2, %xmm5, %xmm0
    vpmaxuq %xmm5, %xmm2, %xmm1
    movdqa  %xmm0, %xmm5
    movdqa  %xmm1, %xmm2

    # Now final sorted values are:
    # xmm4 = elements 0,1
    # xmm5 = elements 2,3
    # xmm2 = elements 4,5
    # xmm3 = elements 6,7

    # Store back
    movdqu  %xmm4, (%rsi,%rcx,8)
    movdqu  %xmm5, 16(%rsi,%rcx,8)
    movdqu  %xmm2, 32(%rsi,%rcx,8)
    movdqu  %xmm3, 48(%rsi,%rcx,8)

    incq    %rcx
    decq    %rdi
    jnz     .Lloop

    ret
    .size sort8, .-sort8
