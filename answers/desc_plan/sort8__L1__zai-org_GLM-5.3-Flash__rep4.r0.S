# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Sorts each group of 8 consecutive longs (a[8g] .. a[8g+7]) in ascending
# order, in place.  n is a positive multiple of 8.
#
# Strategy: per group, an in-register bitonic network on two YMM registers
# (X = a[0..3], Y = a[4..7] of the group), using only AVX/AVX2 (vpcmpgtq,
# vpermq, vblendvpd).  No calls, no stack frame, all registers used are
# caller-saved in the SysV ABI.
#
# Register map (all volatile):
#   YMM0 = X (lower 4 elements)      YMM1 = Y (upper 4 elements)
#   YMM2 = permuted partner vector   YMM3 = compare mask (vpcmpgtq)
#   YMM4 = min vector                YMM5 = max vector
#   YMM6/7/8 = blend direction selectors (constants, loaded once)
#   RDI  = group down-counter        RSI  = running byte pointer
# ---------------------------------------------------------------------------
    .section .rodata
    .p2align 5
# Blend selectors: a final layer is  blend(Wmin, Wmax, SEL)  for ascending
# (SEL's set lanes receive the max) or blend(Wmax, Wmin, SEL) for descending
# (SEL's set lanes receive the min).
.Lsel_a:                    # mixed distance-1 layer: lanes 1,2 take "far" element
    .quad 0, -1, -1, 0
.Lsel_b:                    # distance-2 ascending: max in lanes 2,3
    .quad 0, 0, -1, -1
.Lsel_c:                    # distance-1 ascending: max in lanes 1,3
    .quad 0, -1, 0, -1

    .text
    .globl sort8
    .p2align 4
    .type sort8, @function
sort8:
    sarq  $3, %rdi              # group count = n / 8 (n > 0, multiple of 8)
    testq %rdi, %rdi
    je    .Ldone                # defensive; spec guarantees at least one group
    vmovdqa .Lsel_a(%rip), %ymm6
    vmovdqa .Lsel_b(%rip), %ymm7
    vmovdqa .Lsel_c(%rip), %ymm8

.Lloop:
    vmovdqu (%rsi),  %ymm0      # X = a[g*8+0 .. g*8+3]
    vmovdqu 32(%rsi), %ymm1     # Y = a[g*8+4 .. g*8+7]

    # ---------------- Phase 1: sort X ascending ----------------
    # L1: pair (0,1) ascending, pair (2,3) descending
    #     -> seq becomes bitonic; SEL_A puts max in lanes 1,2
    vpermq $0xB1, %ymm0, %ymm2          # P = [x1,x0,x3,x2]
    vpcmpgtq %ymm2, %ymm0, %ymm3        # M = (X > P)
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4 # MIN = M ? P : X
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5 # MAX = M ? X : P
    vblendvpd %ymm6, %ymm5, %ymm4, %ymm0 # X  = M ? MAX : MIN

    # L2: pairs (0,2),(1,3), min -> lower index
    vpermq $0x4E, %ymm0, %ymm2          # P = [x2,x3,x0,x1]
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
    vblendvpd %ymm7, %ymm5, %ymm4, %ymm0

    # L3: pairs (0,1),(2,3) ascending
    vpermq $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
    vblendvpd %ymm8, %ymm5, %ymm4, %ymm0

    # ---------------- Phase 2: sort Y descending ----------------
    # L4: pair (0,1) descending, pair (2,3) ascending
    vpermq $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendvpd %ymm6, %ymm4, %ymm5, %ymm1 # SEL lanes 1,2 take MIN (mirrored)

    # L5: pairs (0,2),(1,3), max -> lower index
    vpermq $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendvpd %ymm7, %ymm4, %ymm5, %ymm1

    # L6: pairs (0,1),(2,3) descending
    vpermq $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendvpd %ymm8, %ymm4, %ymm5, %ymm1

    # ---------------- Phase 3: bitonic merge (asc, asc) ----------------
    # L7: pairs (0,i+4), min -> X half; no permute needed (same-lane partners)
    vpcmpgtq %ymm1, %ymm0, %ymm3        # M = (X > Y)
    vblendvpd %ymm3, %ymm1, %ymm0, %ymm2 # keep MIN in ymm2 first
    vblendvpd %ymm3, %ymm0, %ymm1, %ymm1 # Y = MAX (uses original X and Y)
    vmovdqa %ymm2, %ymm0                # X = MIN

    # L8: pairs (0,2),(1,3) inside X and (4,6),(5,7) inside Y, min -> lower
    vpermq $0x4E, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
    vblendvpd %ymm7, %ymm5, %ymm4, %ymm0

    vpermq $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendvpd %ymm7, %ymm5, %ymm4, %ymm1

    # L9: pairs (0,1),(2,3) inside X and (4,5),(6,7) inside Y, min -> lower
    vpermq $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm0, %ymm4
    vblendvpd %ymm3, %ymm0, %ymm2, %ymm5
    vblendvpd %ymm8, %ymm5, %ymm4, %ymm0

    vpermq $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vblendvpd %ymm3, %ymm2, %ymm1, %ymm4
    vblendvpd %ymm3, %ymm1, %ymm2, %ymm5
    vblendvpd %ymm8, %ymm5, %ymm4, %ymm1

    # ---------------- store group back, advance ----------------
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)
    addq  $64, %rsi
    decq  %rdi
    jne   .Lloop

.Ldone:
    vzeroupper
    ret
    .size sort8, .-sort8
