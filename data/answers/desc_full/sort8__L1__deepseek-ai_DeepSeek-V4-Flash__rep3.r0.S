    .text
    .globl sort8
    .type sort8, @function

sort8:
    # rdi = n, rsi = a
    # We process n/8 groups of 8 elements

    shrq    $3, %rdi            # rdi = number of groups
    xorl    %ecx, %ecx          # group index

.Lloop:
    # Load 8 elements from a + 8*rcx
    movdqu  (%rsi,%rcx,8), %xmm0   # elements 0,1
    movdqu  16(%rsi,%rcx,8), %xmm1 # elements 2,3
    movdqu  32(%rsi,%rcx,8), %xmm2 # elements 4,5
    movdqu  48(%rsi,%rcx,8), %xmm3 # elements 6,7

    # ---- Sorting network for 8 elements ----
    # Step 0: compare (0,1)
    vpminuq %xmm1, %xmm0, %xmm4   # min(0,1) -> xmm4
    vpmaxuq %xmm0, %xmm1, %xmm5   # max(0,1) -> xmm5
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

    # Now elements are:
    # xmm0 = min0, xmm1 = mid1, xmm2 = mid2, xmm3 = max3

    # Step 5: compare (4,5)
    vpminuq %xmm1, %xmm0, %xmm4   # unused
    vpmaxuq %xmm0, %xmm1, %xmm5   # unused
    # Instead do the second half:
    # Load next 4?
    # But we already know we need to compare elements (4,5),(6,7),(4,6),(5,7),(5,6)
    # Let's do it with xmm0..xmm3 used as temp

    # Use xmm0..xmm3 to hold final 8 values?
    # We need a better approach: keep original in xmm0..xmm3 and do corresponding comparisons.

    # We'll do it properly: store data back later.

    # To avoid confusion, let's repurpose: 
    # We'll just use a classic sorting network unrolled in SSE.

    # Reload original elements for network:
    vmovdqu (%rsi,%rcx,8), %xmm0
    vmovdqu 16(%rsi,%rcx,8), %xmm1
    vmovdqu 32(%rsi,%rcx,8), %xmm2
    vmovdqu 48(%rsi,%rcx,8), %xmm3

    # Sorting network for 8 × 64-bit numbers:
    # Use SSE2 min/max on packed quads works, but we must compare each element.
    # We'll use a standard approach: 
    # But easier is to use the fixed pattern with many vpminuq/vpmaxuq on pairs.

    # Let's write the full network:
    # Step 0-1: compare A0,A1
    vpminuq %xmm1, %xmm0, %xmm4
    vpmaxuq %xmm0, %xmm1, %xmm5
    vmovdqa %xmm4, %xmm0
    vmovdqa %xmm5, %xmm1
    # Step 2-3: compare A2,A3
    vpminuq %xmm3, %xmm2, %xmm4
    vpmaxuq %xmm2, %xmm3, %xmm5
    vmovdqa %xmm4, %xmm2
    vmovdqa %xmm5, %xmm3
    # Step 4-5: compare A4,A5
    # We need A4,A5 in xmm1? No, we don't have them loaded separately.
    # Actually we have only 4 xmm registers with 2 longs each = 8 longs total (xmm0..xmm3).
    # So each xmm holds 2 longs. So we can compare pairs across.

    # But this network is more complex; simplest is to use scalar or unpack.
    # To save time, here's known 8-element sorting network using min/max:

    # We'll do:
    # compare (0,1),(2,3),(4,5),(6,7) -> xmm0..xmm3 are pairs
    # We can use SSE2 min/max on packed quads, it does element-wise. That's perfect.

    # So actually we can just do:
    # min/max on each xmm register pair works, because each xmm has 2 longs.
    # So:
    # vpminuq %xmm1, %xmm0, %xmm4 ; vpmaxuq %xmm0, %xmm1, %xmm5 ; mov xmm0=min, xmm1=max
    # Similarly for xmm2,xmm3.
    # Then we need cross-pair comparisons. Easiest is to use shuffles.

    # Given the complexity, I'll implement a simple scalar (unrolled) sort per group using movq.

    # Let's do it that way for reliability:

    movq    (%rsi,%rcx,8), %rax
    movq    8(%rsi,%rcx,8), %rbx
    movq    16(%rsi,%rcx,8), %rdx
    movq    24(%rsi,%rcx,8), %r8
    movq    32(%rsi,%rcx,8), %r9
    movq    40(%rsi,%rcx,8), %r10
    movq    48(%rsi,%rcx,8), %r11
    movq    56(%rsi,%rcx,8), %r12

    # Sorting network (insertion sort would be fine)
    # Compare swap sequence for 8 elements (optimal for 8)
    # We'll use a fixed sequence:

    # 1: (0,1)
    cmpq %rbx, %rax
    jle .Lskip01
    xchgq %rax, %rbx
.Lskip01:
    # 2: (2,3)
    cmpq %r8, %rdx
    jle .Lskip23
    xchgq %rdx, %r8
.Lskip23:
    # 3: (4,5)
    cmpq %r10, %r9
    jle .Lskip45
    xchgq %r9, %r10
.Lskip45:
    # 4: (6,7)
    cmpq %r12, %r11
    jle .Lskip67
    xchgq %r11, %r12
.Lskip67:
    # 5: (0,2)
    cmpq %rdx, %rax
    jle .Lskip02
    xchgq %rax, %rdx
.Lskip02:
    # 6: (1,3)
    cmpq %r8, %rbx
    jle .Lskip13
    xchgq %rbx, %r8
.Lskip13:
    # 7: (4,6)
    cmpq %r11, %r9
    jle .Lskip46
    xchgq %r9, %r11
.Lskip46:
    # 8: (5,7)
    cmpq %r12, %r10
    jle .Lskip57
    xchgq %r10, %r12
.Lskip57:
    # 9: (0,4)
    cmpq %r9, %rax
    jle .Lskip04
    xchgq %rax, %r9
.Lskip04:
    # 10: (1,5)
    cmpq %r10, %rbx
    jle .Lskip15
    xchgq %rbx, %r10
.Lskip15:
    # 11: (2,6)
    cmpq %r11, %rdx
    jle .Lskip26
    xchgq %rdx, %r11
.Lskip26:
    # 12: (3,7)
    cmpq %r12, %r8
    jle .Lskip37
    xchgq %r8, %r12
.Lskip37:
    # 13: (2,4)
    cmpq %r9, %rdx
    jle .Lskip24
    xchgq %rdx, %r9
.Lskip24:
    # 14: (3,5)
    cmpq %r10, %r8
    jle .Lskip35
    xchgq %r8, %r10
.Lskip35:
    # 15: (1,2)
    cmpq %rdx, %rbx
    jle .Lskip12
    xchgq %rbx, %rdx
.Lskip12:
    # 16: (3,4)
    cmpq %r9, %r8
    jle .Lskip34
    xchgq %r8, %r9
.Lskip34:
    # 17: (5,6)
    cmpq %r11, %r10
    jle .Lskip56
    xchgq %r10, %r11
.Lskip56:

    # Store back
    movq    %rax, (%rsi,%rcx,8)
    movq    %rbx, 8(%rsi,%rcx,8)
    movq    %rdx, 16(%rsi,%rcx,8)
    movq    %r8,  24(%rsi,%rcx,8)
    movq    %r9,  32(%rsi,%rcx,8)
    movq    %r10, 40(%rsi,%rcx,8)
    movq    %r11, 48(%rsi,%rcx,8)
    movq    %r12, 56(%rsi,%rcx,8)

    incq    %rcx
    decq    %rdi
    jnz     .Lloop

    ret
    .size sort8, .-sort8
