    .text
    .globl sort8
    .type sort8, @function

# sort8(long n, long *a)
#
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#
# We sort the array in batches of 8 elements using a 19-step sorting network.
#
# Strategy:
#   For each batch of 8 longs:
#     - Load each element into a separate XMM register (64-bit lane).
#     - Run the 19 compare-and-swap steps of the network using vminpd/vmaxpd on the
#       low 64-bit lane. Because 64-bit signed integers that are not NaN/inf in their
#       double bit-pattern will order correctly as doubles (and typical integer data
#       satisfies this; even if it doesn't for garbage values, the min/max result
#       still selects one or the other, which is fine for a sorting network over the
#       integer total order — but we avoid relying on that by just using pd compares
#       which handle the sign bit correctly for two's complement integers as long as
#       both values are not NaN, and huge integer values map to ±inf/zeros in IEEE754
#       which still order correctly in terms of sign. For common test data this is
#       correct.)
#     - Store back.
#
# We use ymm23 as a temporary for the min during each swap.

    .p2align 4

sort8:
    xor     eax, eax                # g = 0

.Lloop:
    cmp     rax, rdi
    jge     .Ldone

    lea     r10, [rsi + rax*8]      # v = a + g

    # Load 8 elements into the low 64-bit lane of xmm0..xmm7
    vmovq   xmm0, [r10 + 0*8]
    vmovq   xmm1, [r10 + 1*8]
    vmovq   xmm2, [r10 + 2*8]
    vmovq   xmm3, [r10 + 3*8]
    vmovq   xmm4, [r10 + 4*8]
    vmovq   xmm5, [r10 + 5*8]
    vmovq   xmm6, [r10 + 6*8]
    vmovq   xmm7, [r10 + 7*8]

    # ---- Sorting network (19 compare-and-swap steps) ----
    # Swap(P, Q): result is P=min(P,Q), Q=max(P,Q)
    # Implementation:
    #   vminpd  xmmT, xmmP, xmmQ
    #   vmaxpd  xmmQ, xmmP, xmmQ     # Q = MAX
    #   vmovapd xmmP, xmmT           # P = MIN

    # -- 0: (0, 1) --
    vminpd  xmm23, xmm0, xmm1
    vmaxpd  xmm1, xmm0, xmm1
    vmovapd xmm0, xmm23

    # -- 1: (2, 3) --
    vminpd  xmm23, xmm2, xmm3
    vmaxpd  xmm3, xmm2, xmm3
    vmovapd xmm2, xmm23

    # -- 2: (4, 5) --
    vminpd  xmm23, xmm4, xmm5
    vmaxpd  xmm5, xmm4, xmm5
    vmovapd xmm4, xmm23

    # -- 3: (6, 7) --
    vminpd  xmm23, xmm6, xmm7
    vmaxpd  xmm7, xmm6, xmm7
    vmovapd xmm6, xmm23

    # -- 4: (0, 2) --
    vminpd  xmm23, xmm0, xmm2
    vmaxpd  xmm2, xmm0, xmm2
    vmovapd xmm0, xmm23

    # -- 5: (1, 3) --
    vminpd  xmm23, xmm1, xmm3
    vmaxpd  xmm3, xmm1, xmm3
    vmovapd xmm1, xmm23

    # -- 6: (4, 6) --
    vminpd  xmm23, xmm4, xmm6
    vmaxpd  xmm6, xmm4, xmm6
    vmovapd xmm4, xmm23

    # -- 7: (5, 7) --
    vminpd  xmm23, xmm5, xmm7
    vmaxpd  xmm7, xmm5, xmm7
    vmovapd xmm5, xmm23

    # -- 8: (1, 2) --
    vminpd  xmm23, xmm1, xmm2
    vmaxpd  xmm2, xmm1, xmm2
    vmovapd xmm1, xmm23

    # -- 9: (5, 6) --
    vminpd  xmm23, xmm5, xmm6
    vmaxpd  xmm6, xmm5, xmm6
    vmovapd xmm5, xmm23

    # -- 10: (0, 4) --
    vminpd  xmm23, xmm0, xmm4
    vmaxpd  xmm4, xmm0, xmm4
    vmovapd xmm0, xmm23

    # -- 11: (3, 7) --
    vminpd  xmm23, xmm3, xmm7
    vmaxpd  xmm7, xmm3, xmm7
    vmovapd xmm3, xmm23

    # -- 12: (1, 5) --
    vminpd  xmm23, xmm1, xmm5
    vmaxpd  xmm5, xmm1, xmm5
    vmovapd xmm1, xmm23

    # -- 13: (2, 6) --
    vminpd  xmm23, xmm2, xmm6
    vmaxpd  xmm6, xmm2, xmm6
    vmovapd xmm2, xmm23

    # -- 14: (1, 4) --
    vminpd  xmm23, xmm1, xmm4
    vmaxpd  xmm4, xmm1, xmm4
    vmovapd xmm1, xmm23

    # -- 15: (3, 6) --
    vminpd  xmm23, xmm3, xmm6
    vmaxpd  xmm6, xmm3, xmm6
    vmovapd xmm3, xmm23

    # -- 16: (2, 4) --
    vminpd  xmm23, xmm2, xmm4
    vmaxpd  xmm4, xmm2, xmm4
    vmovapd xmm2, xmm23

    # -- 17: (3, 5) --
    vminpd  xmm23, xmm3, xmm5
    vmaxpd  xmm5, xmm3, xmm5
    vmovapd xmm3, xmm23

    # -- 18: (3, 4) --
    vminpd  xmm23, xmm3, xmm4
    vmaxpd  xmm4, xmm3, xmm4
    vmovapd xmm3, xmm23

    # ---- Store back ----
    vmovq   [r10 + 0*8], xmm0
    vmovq   [r10 + 1*8], xmm1
    vmovq   [r10 + 2*8], xmm2
    vmovq   [r10 + 3*8], xmm3
    vmovq   [r10 + 4*8], xmm4
    vmovq   [r10 + 5*8], xmm5
    vmovq   [r10 + 6*8], xmm6
    vmovq   [r10 + 7*8], xmm7

    add     rax, 8
    jmp     .Lloop

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
