    .globl sort8
    .text
    .p2align 4

    # The NET table as pairs of indices
    # We'll load them into registers for use
    # NET: {0,1},{2,3},{4,5},{6,7},{0,2},{1,3},{4,6},{5,7},{1,2},{5,6},
    #       {0,4},{3,7},{1,5},{2,6},{1,4},{3,6},{2,4},{3,5},{3,4}

sort8:
    # System V ABI:
    #   rdi = n
    #   rsi = a
    # clobbers: rax, rcx, rdx, r8-r11, xmm0-xmm15
    # preserves: rbx, rbp, r12-r15, rsp

    # Check if n is 0 (shouldn't happen per spec, but just in case)
    test    rdi, rdi
    jz      .Ldone

    mov     rbx, rsi          # rbx = pointer to current block of 8
    mov     r12, rdi          # r12 = n
    shr     r12, 3            # r12 = n/8 = number of blocks
    jz      .Ldone            # if n < 8, nothing to do

.Louter_loop:
    # Load 8 longs into xmm0-xmm7 (each holding one 64-bit value)
    movq    0*8(rbx),  xmm0
    movq    1*8(rbx),  xmm1
    movq    2*8(rbx),  xmm2
    movq    3*8(rbx),  xmm3
    movq    4*8(rbx),  xmm4
    movq    5*8(rbx),  xmm5
    movq    6*8(rbx),  xmm6
    movq    7*8(rbx),  xmm7

    # Comparator network: 19 compare-exchange operations
    # Each: compare two values, swap if out of order
    # We use cmplt to get a mask, then blend

    # Comparator 0: indices 0, 1
    # Compare xmm0 and xmm1; if xmm0 > xmm1, swap
    movapd  xmm8, xmm0
    cmpltd  xmm8, xmm1      # xmm8 = (xmm0 < xmm1) ? -1 : 0, per element
    # Actually for 64-bit: use movq to load into register, or use integer compare
    # Let's use integer approach: compare with cmov or use min/max

    # For 64-bit integers, we can use:
    # min: vminsd won't work for integers. Use cmov or bit manipulation.
    # Simpler: use cmovge/cmovlt on the scalar values.
    # But we're using XMM registers with 64-bit data. Let's extract, compare, put back.
    # Alternative: use the fact that we can do:
    #   min = (a < b) ? a : b
    #   max = (a < b) ? b : a
    # Using SSE2 integer min/max: pminsq and pmaxsq are AVX2.
    # For SSE2, there's no pminsd/pmaxsd for 64-bit signed.
    # Let's use the min/max via cmov on 64-bit integers.

    # Actually, let me reconsider. Since we need signed 64-bit min/max,
    # and SSE2 doesn't have 64-bit signed min/max, let's do it with
    # scalar cmov instructions by extracting to GPRs, comparing, and storing back.
    # But that's 19 * 2 loads + comparisons + stores = lots of work.

    # Better approach: use the comparison mask technique with bitwise ops.
    # For each pair (i, j):
    #   mask_i = (val_i < val_j) ? 0 : ~0    (i.e., keep val_i if it's smaller)
    #   min_ij = val_i & mask_i | val_j & ~mask_i
    #   max_ij = val_i & ~mask_i | val_j & mask_i

    # But "val_i < val_j" needs a comparison. With 64-bit signed integers in XMM,
    # we can't directly do signed compare and get a full 64-bit mask in SSE2.

    # Let's just use the simple approach: extract to GPR, compare, conditionally move, store back.
    # We'll do this for all 19 comparators.

    # I'll use a helper macro-like pattern. Since GAS doesn't have great macros
    # for this, let me just write it out. To keep things manageable, I'll use
    # the approach of moving values to GPRs, comparing, and using cmov.

    # Actually, here's a cleaner idea: for each compare-exchange of indices i and j,
    # do:
    #   movq xmm_i, rax
    #   movq xmm_j, rcx
    #   cmp rax, rcx
    #   cmovg rax, rcx    # if rax > rcx, rax = rcx (rax becomes min)
    #   cmp ...           # need to get max too
    # This gets messy. Let me think differently.

    # For each comparator (i, j):
    #   a = val[i], b = val[j]
    #   if a > b: swap
    # Equivalent:
    #   min_ab = a < b ? a : b
    #   max_ab = a < b ? b : a
    #   val[i] = min_ab
    #   val[j] = max_ab

    # Using 64-bit integer operations in GPRs:
    #   movq  xmm_i, rax
    #   movq  xmm_j, rcx
    #   mov   r8, rax
    #   cmp   rax, rcx
    #   cmovg rax, rcx    # rax = min(a,b) if a > b then rax=rcx... wait
    #   # Actually: cmp rax, rcx sets flags based on rax - rcx
    #   # if a > b: rax should become b, rcx should become a
    #   # if a <= b: no change
    #   cmovg r8, rcx     # r8 = max? No...
    
    # Let me be more careful:
    #   a is in rax, b is in rcx
    #   We want: if a > b, swap them.
    #   After: min in rax, max in rcx
    #   cmp rax, rcx
    #   jle .skip_swap
    #   xchg rax, rcx
    # .skip_swap:
    #   movq rax, xmm_i
    #   movq rcx, xmm_j

    # That works! Let's use this pattern for all 19 comparators.

    # Comparator 0: (0, 1)
    movq    xmm0, rax
    movq    xmm1, rcx
    cmp     rax, rcx
    jle     .Lc0_skip
    xchg    rax, rcx
.Lc0_skip:
    movq    rax, xmm0
    movq    rcx, xmm1

    # Comparator 1: (2, 3)
    movq    xmm2, rdx
    movq    xmm3, r8
    cmp     rdx, r8
    jle     .Lc1_skip
    xchg    rdx, r8
.Lc1_skip:
    movq    rdx, xmm2
    movq    r8, xmm3

    # Comparator 2: (4, 5)
    movq    xmm4, r9
    movq    xmm5, r10
    cmp     r9, r10
    jle     .Lc2_skip
    xchg    r9, r10
.Lc2_skip:
    movq    r9, xmm4
    movq    r10, xmm5

    # Comparator 3: (6, 7)
    movq    xmm6, r11
    movq    xmm7, r12   # wait, r12 holds n/8! Need to be careful
    # Oops, r12 is being used for the outer loop counter. Let me use different regs.
    # Let me restart with a better register allocation.

.Louter_loop:
    # Load 8 longs into xmm0-xmm7
    movq    0*8(rbx),  xmm0
    movq    1*8(rbx),  xmm1
    movq    2*8(rbx),  xmm2
    movq    3*8(rbx),  xmm3
    movq    4*8(rbx),  xmm4
    movq    5*8(rbx),  xmm5
    movq    6*8(rbx),  xmm6
    movq    7*8(rbx),  xmm7

    # For each comparator, extract two 64-bit values, compare, conditionally swap, store back.
    # Use rax, rcx, rdx, r8, r9, r10, r11 as scratch for GPR operations.

    # C0: (0,1)
    movq    xmm0, rax
    movq    xmm1, rcx
    cmp     rax, rcx
    jle     .Lc0
    xchg    rax, rcx
.Lc0:
    movq    rax, xmm0
    movq    rcx, xmm1

    # C1: (2,3)
    movq    xmm2, rdx
    movq    xmm3, r8
    cmp     rdx, r8
    jle     .Lc1
    xchg    rdx, r8
.Lc1:
    movq    rdx, xmm2
    movq    r8, xmm3

    # C2: (4,5)
    movq    xmm4, r9
    movq    xmm5, r10
    cmp     r9, r10
    jle     .Lc2
    xchg    r9, r10
.Lc2:
    movq    r9, xmm4
    movq    r10, xmm5

    # C3: (6,7)
    movq    xmm6, r11
    movq    xmm7, rax   # reuse rax
    cmp     r11, rax
    jle     .Lc3
    xchg    r11, rax
.Lc3:
    movq    r11, xmm6
    movq    rax, xmm7

    # C4: (0,2)
    movq    xmm0, rcx   # val[0]
    movq    xmm2, rdx   # val[2]
    cmp     rcx, rdx
    jle     .Lc4
    xchg    rcx, rdx
.Lc4:
    movq    rcx, xmm0
    movq    rdx, xmm2

    # C5: (1,3)
    movq    xmm1, r8    # val[1]
    movq    xmm3, r10   # val[3]
    cmp     r8, r10
    jle     .Lc5
    xchg    r8, r10
.Lc5:
    movq    r8, xmm1
    movq    r10, xmm3

    # C6: (4,6)
    movq    xmm4, r9    # val[4]
    movq    xmm6, r11   # val[6]
    cmp     r9, r11
    jle     .Lc6
    xchg    r9, r11
.Lc6:
    movq    r9, xmm4
    movq    r11, xmm6

    # C7: (5,7)
    movq    xmm5, r10   # val[5]  -- wait, r10 was used for val[3] in C5, but after C5 r10 has val[3]
    # Let me re-trace the register contents after each step.
    # This is getting complicated. Let me use a different approach.
    
    # Actually, let me just be very careful and track which XMM register holds which index.
    # Initially:
    #   xmm0 = a[0], xmm1 = a[1], xmm2 = a[2], xmm3 = a[3]
    #   xmm4 = a[4], xmm5 = a[5], xmm6 = a[6], xmm7 = a[7]
    
    # After C0 (0,1): xmm0=min(old a0,a1), xmm1=max(old a0,a1)
    # After C1 (2,3): xmm2=min(old a2,a3), xmm3=max(old a2,a3)
    # After C2 (4,5): xmm4=min(old a4,a5), xmm5=max(old a4,a5)
    # After C3 (6,7): xmm6=min(old a6,a7), xmm7=max(old a6,a7)
    # After C4 (0,2): xmm0=min(xmm0,xmm2), xmm2=max(xmm0,xmm2)  [using original values from before C4]
    # etc.

    # The issue is that when I do C4, I need the CURRENT values of index 0 and index 2.
    # So I should always read from the XMM registers that currently hold those indices.
    
    # Let me redo this properly, reading from XMM registers each time.

.Louter_loop2:
    movq    0*8(rbx),  xmm0
    movq    1*8(rbx),  xmm1
    movq    2*8(rbx),  xmm2
    movq    3*8(rbx),  xmm3
    movq    4*8(rbx),  xmm4
    movq    5*8(rbx),  xmm5
    movq    6*8(rbx),  xmm6
    movq    7*8(rbx),  xmm7

    # C0: compare-exchange (0,1)
    movq    xmm0, rax
    movq    xmm1, rcx
    cmp     rax, rcx
    jle     .Lc0_done
    xchg    rax, rcx
.Lc0_done:
    movq    rax, xmm0
    movq    rcx, xmm1

    # C1: compare-exchange (2,3)
    movq    xmm2, rdx
    movq    xmm3, r8
    cmp     rdx, r8
    jle     .Lc1_done
    xchg    rdx, r8
.Lc1_done:
    movq    rdx, xmm2
    movq    r8, xmm3

    # C2: compare-exchange (4,5)
    movq    xmm4, r9
    movq    xmm5, r10
    cmp     r9, r10
    jle     .Lc2_done
    xchg    r9, r10
.Lc2_done:
    movq    r9, xmm4
    movq    r10, xmm5

    # C3: compare-exchange (6,7)
    movq    xmm6, r11
    movq    xmm7, rax
    cmp     r11, rax
    jle     .Lc3_done
    xchg    r11, rax
.Lc3_done:
    movq    r11, xmm6
    movq    rax, xmm7

    # C4: compare-exchange (0,2)
    movq    xmm0, rcx
    movq    xmm2, rdx
    cmp     rcx, rdx
    jle     .Lc4_done
    xchg    rcx, rdx
.Lc4_done:
    movq    rcx, xmm0
    movq    rdx, xmm2

    # C5: compare-exchange (1,3)
    movq    xmm1, r8
    movq    xmm3, r10
    cmp     r8, r10
    jle     .Lc5_done
    xchg    r8, r10
.Lc5_done:
    movq    r8, xmm1
    movq    r10, xmm3

    # C6: compare-exchange (4,6)
    movq    xmm4, r9
    movq    xmm6, r11
    cmp     r9, r11
    jle     .Lc6_done
    xchg    r9, r11
.Lc6_done:
    movq    r9, xmm4
    movq    r11, xmm6

    # C7: compare-exchange (5,7)
    movq    xmm5, rax
    movq    xmm7, r10
    cmp     rax, r10
    jle     .Lc7_done
    xchg    rax, r10
.Lc7_done:
    movq    rax, xmm5
    movq    r10, xmm7

    # C8: compare-exchange (1,2)
    movq    xmm1, r8
    movq    xmm2, rdx
    cmp     r8, rdx
    jle     .Lc8_done
    xchg    r8, rdx
.Lc8_done:
    movq    r8, xmm1
    movq    rdx, xmm2

    # C9: compare-exchange (5,6)
    movq    xmm5, rax
    movq    xmm6, r11
    cmp     rax, r11
    jle     .Lc9_done
    xchg    rax, r11
.Lc9_done:
    movq    rax, xmm5
    movq    r11, xmm6

    # C10: compare-exchange (0,4)
    movq    xmm0, rcx
    movq    xmm4, r9
    cmp     rcx, r9
    jle     .Lc10_done
    xchg    rcx, r9
.Lc10_done:
    movq    rcx, xmm0
    movq    r9, xmm4

    # C11: compare-exchange (3,7)
    movq    xmm3, r10
    movq    xmm7, r8
    cmp     r10, r8
    jle     .Lc11_done
    xchg    r10, r8
.Lc11_done:
    movq    r10, xmm3
    movq    r8, xmm7

    # C12: compare-exchange (1,5)
    movq    xmm1, rdx
    movq    xmm5, r11
    cmp     rdx, r11
    jle     .Lc12_done
    xchg    rdx, r11
.Lc12_done:
    movq    rdx, xmm1
    movq    r11, xmm5

    # C13: compare-exchange (2,6)
    movq    xmm2, rax
    movq    xmm6, rcx
    cmp     rax, rcx
    jle     .Lc13_done
    xchg    rax, rcx
.Lc13_done:
    movq    rax, xmm2
    movq    rcx, xmm6

    # C14: compare-exchange (1,4)
    movq    xmm1, rdx
    movq    xmm4, r9
    cmp     rdx, r9
    jle     .Lc14_done
    xchg    rdx, r9
.Lc14_done:
    movq    rdx, xmm1
    movq    r9, xmm4

    # C15: compare-exchange (3,6)
    movq    xmm3, r10
    movq    xmm6, rcx
    cmp     r10, rcx
    jle     .Lc15_done
    xchg    r10, rcx
.Lc15_done:
    movq    r10, xmm3
    movq    rcx, xmm6

    # C16: compare-exchange (2,4)
    movq    xmm2, rax
    movq    xmm4, r9
    cmp     rax, r9
    jle     .Lc16_done
    xchg    rax, r9
.Lc16_done:
    movq    rax, xmm2
    movq    r9, xmm4

    # C17: compare-exchange (3,5)
    movq    xmm3, r10
    movq    xmm5, r11
    cmp     r10, r11
    jle     .Lc17_done
    xchg    r10, r11
.Lc17_done:
    movq    r10, xmm3
    movq    r11, xmm5

    # C18: compare-exchange (3,4)
    movq    xmm3, r10
    movq    xmm4, r9
    cmp     r10, r9
    jle     .Lc18_done
    xchg    r10, r9
.Lc18_done:
    movq    r10, xmm3
    movq    r9, xmm4

    # Store back:
    # We need to figure out which GPR holds which index.
    # After all comparators, the XMM registers still hold the final values
    # because we always wrote back to the XMM regs. So we just store them.
    movq    xmm0, 0*8(rbx)
    movq    xmm1, 1*8(rbx)
    movq    xmm2, 2*8(rbx)
    movq    xmm3, 3*8(rbx)
    movq    xmm4, 4*8(rbx)
    movq    xmm5, 5*8(rbx)
    movq    xmm6, 6*8(rbx)
    movq    xmm7, 7*8(rbx)

    # Advance to next block
    add     rbx, 64
    dec     r12
    jnz     .Louter_loop2

.Ldone:
    ret
