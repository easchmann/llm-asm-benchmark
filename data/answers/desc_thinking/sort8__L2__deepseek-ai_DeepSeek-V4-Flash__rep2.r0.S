    .text
    .globl sort8
sort8:
    # rdi = n, rsi = a
    # We need to handle n/8 blocks, each of 8 longs (64 bytes)
    
    xor     %ecx, %ecx              # block index counter (0 .. n/8-1)

loop_blocks:
    cmp     %rdi, %rcx              # if counter*8 >= n? Actually we will use rcx for byte offset.
    # We'll use rcx as byte offset instead. Start at 0.
    
    lea     (%rsi,%rcx), %r10       # r10 = pointer to current block (since rcx is byte offset)

    # Load 8 longs into YMM registers (AVX allowed)
    vmovdqu (%r10), %ymm0           # a0..a3
    vmovdqu 32(%r10), %ymm1         # a4..a7

    # We'll sort using a sorting network: 8 elements, 19 comparators.
    # Use vminpd/vmaxpd? No, we need signed 64-bit integers. Use vpminsq? AVX2 doesn't have that.
    # We'll use pminuq/ pmaxuq? Not signed. So better convert? No.
    # For 64-bit signed, we can do compare and blend manually.

    # Actually easier: use min/max with sign trick? Or use comparison + blendv.
    # We'll use a straightforward approach: use vpcmpgtq to compare, then blend.

    # We'll process pairs:
    # Extract lanes 0..7 from ymm0 and ymm1 (using vextracti128 and vpermq)
    
    vperm2i128 $0x20, %ymm0, %ymm1, %ymm2   # ymm2 = lanes 0,1 (a0,a1,a2,a3)
    vperm2i128 $0x31, %ymm0, %ymm1, %ymm3   # ymm3 = lanes 2,3 (a4,a5,a6,a7)

    # Now we have 8 elements in ymm2 and ymm3 (each 4 longs)

    # ---------- sorting network: comparisons (0,1), (2,3), (4,5), (6,7) first
    vmovdqa %ymm2, %ymm4
    vmovdqa %ymm3, %ymm5
    # We'll do pairwise min/max within each 128-bit lane:
    # For each lane, compare low 64-bit of each 128-bit lane? Actually we have 4 64-bit per lane.
    # We'll do horizontal pairwise for each register separately.

    # But easier: use the fact that we can use vpermq to rearrange lanes and compare.

    # Let's try a known 8-element sorting network:
    # Step1: compare (0,1), (2,3), (4,5), (6,7)
    # Step2: compare (0,2), (1,3), (4,6), (5,7)
    # Step3: compare (2,4), (3,5)
    # Step4: compare (1,4), (3,6)
    # Step5: compare (1,2), (3,4), (5,6)
    # Step6: compare (2,3), (4,5)
    # Step7: compare (1,2), (3,4), (5,6)
    # Step8: compare (2,3), (4,5)
    # Step9: compare (3,4)

    # This is a standard optimal sorting network for 8.

    # We'll implement each comparison using vpcmpgtq (signed 64-bit) and blend.

    # To do that, we need to extract and reinsert lanes. It will be messy.

    # ALTERNATIVE: Use a simple insertion sort or bubble sort – but requirement says no function calls, but we can just do loop inside? Actually we can do a simple O(n^2) within each block; fine.

    # Let's just do a straightforward selection sort or bubble sort on 8 elements using scalar comparisons.

    # Since n/8 blocks are independent, we can just write a bubble sort for 8 elements.

    # We'll copy 8 longs to stack? But we have them in registers.

    # Let's just do: for i=0..6, for j=i+1..7, compare and swap.

    # We'll use scalar loads/stores – but efficiency is not critical.

    # So:
    movq    %r10, %r11              # current block pointer

    # We'll store values to stack for sorting – but that's okay, we can use registers.

    # Instead, do it in registers with vmovdqu, but we need to extract.

    # Let's just do the sorting network using scalar operations.

    # Load 8 longs into regular registers
    movq    0(%r11), %rax
    movq    8(%r11), %rbx
    movq    16(%r11), %rcx
    movq    24(%r11), %rdx
    movq    32(%r11), %rsi2
    movq    40(%r11), %rdi2
    movq    48(%r11), %r8
    movq    56(%r11), %r9

    # Sorting network implementation (swap macro not available, so inline)

    # (0,1)
    cmp     %rbx, %rax
    jle     1f
    xchg    %rax, %rbx
1:
    # (2,3)
    cmp     %rdx, %rcx
    jle     2f
    xchg    %rcx, %rdx
2:
    # (4,5)
    cmp     %rdi2, %rsi2
    jle     3f
    xchg    %rsi2, %rdi2
3:
    # (6,7)
    cmp     %r9, %r8
    jle     4f
    xchg    %r8, %r9
4:
    # (0,2)
    cmp     %rcx, %rax
    jle     5f
    xchg    %rax, %rcx
5:
    # (1,3)
    cmp     %rdx, %rbx
    jle     6f
    xchg    %rbx, %rdx
6:
    # (4,6)
    cmp     %r8, %rsi2
    jle     7f
    xchg    %rsi2, %r8
7:
    # (5,7)
    cmp     %r9, %rdi2
    jle     8f
    xchg    %rdi2, %r9
8:
    # (2,4)
    cmp     %rsi2, %rcx
    jle     9f
    xchg    %rcx, %rsi2
9:
    # (3,5)
    cmp     %rdi2, %rdx
    jle     10f
    xchg    %rdx, %rdi2
10:
    # (1,4)
    cmp     %rsi2, %rbx
    jle     11f
    xchg    %rbx, %rsi2
11:
    # (3,6)
    cmp     %r8, %rdx
    jle     12f
    xchg    %rdx, %r8
12:
    # (1,2)
    cmp     %rcx, %rbx
    jle     13f
    xchg    %rbx, %rcx
13:
    # (3,4)
    cmp     %rsi2, %rdx
    jle     14f
    xchg    %rdx, %rsi2
14:
    # (5,6)
    cmp     %r8, %rdi2
    jle     15f
    xchg    %rdi2, %r8
15:
    # (2,3)
    cmp     %rdx, %rcx
    jle     16f
    xchg    %rcx, %rdx
16:
    # (4,5)
    cmp     %rdi2, %rsi2
    jle     17f
    xchg    %rsi2, %rdi2
17:
    # (1,2)
    cmp     %rcx, %rbx
    jle     18f
    xchg    %rbx, %rcx
18:
    # (3,4)
    cmp     %rsi2, %rdx
    jle     19f
    xchg    %rdx, %rsi2
19:
    # (5,6)
    cmp     %r8, %rdi2
    jle     20f
    xchg    %rdi2, %r8
20:
    # (2,3)
    cmp     %rdx, %rcx
    jle     21f
    xchg    %rcx, %rdx
21:
    # (4,5)
    cmp     %rdi2, %rsi2
    jle     22f
    xchg    %rsi2, %rdi2
22:
    # (3,4)
    cmp     %rsi2, %rdx
    jle     23f
    xchg    %rdx, %rsi2
23:

    # Store back
    movq    %rax, 0(%r11)
    movq    %rbx, 8(%r11)
    movq    %rcx, 16(%r11)
    movq    %rdx, 24(%r11)
    movq    %rsi2, 32(%r11)
    movq    %rdi2, 40(%r11)
    movq    %r8, 48(%r11)
    movq    %r9, 56(%r11)

    # Advance to next block
    addq    $64, %rcx               # 8 longs * 8 bytes
    cmp     %rdi, %rcx
    jl      loop_blocks

    ret
