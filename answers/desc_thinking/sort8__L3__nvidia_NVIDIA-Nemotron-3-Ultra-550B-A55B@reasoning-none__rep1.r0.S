#include <immintrin.h>

.text
.align 16
.globl sort8
.type sort8, @function

sort8:
    # Arguments:
    # %rdi = n (number of elements, multiple of 8)
    # %rsi = a (pointer to array of long)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %rbp        # rbp = base pointer a
    testq   %rbx, %rbx
    jz      .L_done           # if n==0, nothing to do

    # Constants for shuffle masks (load once outside loop)
    # All immediates are 32-bit mask values for vpermd (ymm registers).
    # VPERMD treats the ymm register as 8 x 32-bit lanes. Since we operate on
    # 64-bit elements, each element occupies two consecutive 32-bit lanes.
    # The masks below are chosen to swap 64-bit elements by swapping their
    # corresponding 32-bit lane pairs.

    # Preload shuffle masks into registers to avoid re-loading immediates.
    # We use general purpose registers and then vpinsrd/vmovd to xmm, then vpmovd to ymm?
    # Actually, vpermd takes a memory operand or ymm register for the mask.
    # Using memory operands for masks inside the loop is efficient enough (L1 hit).
    # We will place the mask constants in .rodata and reference them via RIP.

    # Align loop entry
    .align 16
.L_loop:
    # Load 8 elements (64 bytes) from [rbp] into ymm0
    vmovdqu  (%rbp), %ymm0

    # ---- Sorting Network for 8 elements (Batcher's odd-even mergesort) ----
    # Comparators: (0,1) (2,3) (4,5) (6,7)
    vmovdqa  %ymm0, %ymm1
    vpermd   .L_mask_swap01(%rip), %ymm0, %ymm1   # ymm1 = swap adjacent pairs (0<->1, 2<->3, ...)
    vmaxpd   %ymm1, %ymm0, %ymm2                  # ymm2 = max(y0, y1) -> high of each pair
    vminpd   %ymm1, %ymm0, %ymm0                  # ymm0 = min(y0, y1) -> low of each pair
    # Merge: ymm0 has lows, ymm2 has highs. Interleave: low0, high0, low1, high1, ...
    # Mask to interleave 64-bit elements from two ymm registers (lows and highs).
    # Input ymm0: [L0, L1, L2, L3] (each L is 64-bit, packed in 128-bit lanes)
    # Input ymm2: [H0, H1, H2, H3]
    # Want: [L0, H0, L1, H1, L2, H2, L3, H3]
    vperm2f128 $0x20, %ymm2, %ymm0, %ymm3  # ymm3 = [L2, L3, H2, H3] (high 128 of ymm0, high 128 of ymm2)
    vperm2f128 $0x31, %ymm2, %ymm0, %ymm1  # ymm1 = [L0, L1, H0, H1] (low 128 of ymm0, low 128 of ymm2)
    # Now shuffle within 128-bit lanes to interleave 64-bit elements
    # Mask for vpermd: swap 32-bit halves of each 64-bit element? No.
    # We have in ymm1 (lanes 0-3): L0_lo, L0_hi, L1_lo, L1_hi, H0_lo, H0_hi, H1_lo, H1_hi
    # Want: L0_lo, L0_hi, H0_lo, H0_hi, L1_lo, L1_hi, H1_lo, H1_hi
    # Indices (0..7): 0,1, 4,5, 2,3, 6,7
    vpermd   .L_mask_interleave(%rip), %ymm1, %ymm1
    vpermd   .L_mask_interleave(%rip), %ymm3, %ymm3
    # ymm1 = [L0, H0, L1, H1], ymm3 = [L2, H2, L3, H3]
    vperm2f128 $0x20, %ymm3, %ymm1, %ymm0  # ymm0 = [L0, H0, L1, H1, L2, H2, L3, H3] -> Sorted pairs

    # ---- Stage 2: Merge pairs into 4-element sorted sequences ----
    # Comparators: (0,2) (1,3) (4,6) (5,7)
    vmovdqa  %ymm0, %ymm1
    vpermd   .L_mask_swap02(%rip), %ymm0, %ymm1  # swap elements distance 2 (indices 0<->2, 1<->3, 4<->6, 5<->7)
    vmaxpd   %ymm1, %ymm0, %ymm2
    vminpd   %ymm1, %ymm0, %ymm0
    # Interleave again (distance 2 merge)
    vperm2f128 $0x20, %ymm2, %ymm0, %ymm3
    vperm2f128 $0x31, %ymm2, %ymm0, %ymm1
    vpermd   .L_mask_interleave2(%rip), %ymm1, %ymm1
    vpermd   .L_mask_interleave2(%rip), %ymm3, %ymm3
    vperm2f128 $0x20, %ymm3, %ymm1, %ymm0

    # ---- Stage 3: Merge 4-element sequences into 8-element sorted sequence ----
    # Comparators: (0,4) (1,5) (2,6) (3,7)
    vmovdqa  %ymm0, %ymm1
    vpermd   .L_mask_swap04(%rip), %ymm0, %ymm1  # swap halves (0<->4, 1<->5, 2<->6, 3<->7)
    vmaxpd   %ymm1, %ymm0, %ymm2
    vminpd   %ymm1, %ymm0, %ymm0
    # Final interleave (merge two halves)
    vperm2f128 $0x20, %ymm2, %ymm0, %ymm3
    vperm2f128 $0x31, %ymm2, %ymm0, %ymm1
    vpermd   .L_mask_interleave(%rip), %ymm1, %ymm1
    vpermd   .L_mask_interleave(%rip), %ymm3, %ymm3
    vperm2f128 $0x20, %ymm3, %ymm1, %ymm0

    # Store sorted 8 elements back to memory
    vmovdqu  %ymm0, (%rbp)

    addq    $8, %rbp         # advance pointer by 8 elements (64 bytes)
    subq    $8, %rbx         # decrement count by 8
    jnz     .L_loop

.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 32
# vpermd masks (8 x 32-bit indices)
# Elements are 64-bit, so element i occupies 32-bit lanes 2*i and 2*i+1.
# To swap element i and j, map lanes 2*i->2*j, 2*i+1->2*j+1, etc.

# Swap adjacent pairs (0<->1, 2<->3, 4<->5, 6<->7)
# Element 0 (lanes 0,1) <-> Element 1 (lanes 2,3) -> Map 0->2, 1->3, 2->0, 3->1
# Element 2 (lanes 4,5) <-> Element 3 (lanes 6,7) -> Map 4->6, 5->7, 6->4, 7->5
# Element 4 (lanes 8,9) <-> Element 5 (lanes 10,11) -> Map 8->10, 9->11, 10->8, 11->9
# Element 6 (lanes 12,13) <-> Element 7 (lanes 14,15) -> Map 12->14, 13->15, 14->12, 15->13
# Mask (lane index for each destination lane 0..15):
# Dest 0 gets src 2, Dest 1 gets src 3, Dest 2 gets src 0, Dest 3 gets src 1
# Dest 4 gets src 6, Dest 5 gets src 7, Dest 6 gets src 4, Dest 7 gets src 5
# Dest 8 gets src 10, Dest 9 gets src 11, Dest 10 gets src 8, Dest 11 gets src 9
# Dest 12 gets src 14, Dest 13 gets src 15, Dest 14 gets src 12, Dest 15 gets src 13
.L_mask_swap01:
    .long 2, 3, 0, 1, 6, 7, 4, 5, 10, 11, 8, 9, 14, 15, 12, 13

# Interleave mask for merging two 4-element sequences (after vperm2f128 $0x31/$0x20)
# Input ymm1 (low 128): [L0, L1, H0, H1] -> lanes: L0_lo,L0_hi, L1_lo,L1_hi, H0_lo,H0_hi, H1_lo,H1_hi (indices 0..7)
# Input ymm3 (high 128): [L2, L3, H2, H3] -> lanes 8..15 similarly.
# Want output: [L0, H0, L1, H1] -> lanes: L0_lo,L0_hi, H0_lo,H0_hi, L1_lo,L1_hi, H1_lo,H1_hi
# Mapping for low 128 (lanes 0-7): 0->0, 1->1, 4->2, 5->3, 2->4, 3->5, 6->6, 7->7
# Mapping for high 128 (lanes 8-15): 8->8, 9->9, 12->10, 13->11, 10->12, 11->13, 14->14, 15->15
.L_mask_interleave:
    .long 0, 1, 4, 5, 2, 3, 6, 7, 8, 9, 12, 13, 10, 11, 14, 15

# Swap distance 2 (0<->2, 1<->3, 4<->6, 5<->7)
# Element 0 (0,1) <-> Element 2 (4,5) -> 0->4, 1->5, 4->0, 5->1
# Element 1 (2,3) <-> Element 3 (6,7) -> 2->6, 3->7, 6->2, 7->3
# Element 4 (8,9) <-> Element 6 (12,13) -> 8->12, 9->13, 12->8, 13->9
# Element 5 (10,11) <-> Element 7 (14,15) -> 10->14, 11->15, 14->10, 15->11
.L_mask_swap02:
    .long 4, 5, 6, 7, 0, 1, 2, 3, 12, 13, 14, 15, 8, 9, 10, 11

# Interleave mask for distance-2 merge
# After vperm2f128, low 128 has [L0, L2, H0, H2] (lanes 0-7: 0,1, 4,5, 8,9, 12,13)
# High 128 has [L1, L3, H1, H3] (lanes 8-15: 2,3, 6,7, 10,11, 14,15)
# Want low 128: [L0, H0, L2, H2] -> 0,1, 8,9, 4,5, 12,13
# Want high 128: [L1, H1, L3, H3] -> 2,3, 10,11, 6,7, 14,15
.L_mask_interleave2:
    .long 0, 1, 8, 9, 4, 5, 12, 13, 2, 3, 10, 11, 6, 7, 14, 15

# Swap halves (0<->4, 1<->5, 2<->6, 3<->7)
# Element i (lanes 2i, 2i+1) <-> Element i+4 (lanes 2i+8, 2i+9)
# Map 0->8, 1->9, 8->0, 9->1; 2->10, 3->11, 10->2, 11->3; 4->12, 5->13, 12->4, 13->5; 6->14, 7->15, 14->6, 15->7
.L_mask_swap04:
    .long 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7

.size sort8, .-sort8
