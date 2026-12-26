# sort8(long n, long *a)
# Sorts each consecutive group of 8 elements of a into ascending order, in place.
# Uses an AVX2 implementation of the 19 compare-exchange sorting network for 8 elements.
# Elements 0..3 live in %ymm0 (lanes 0..3), elements 4..7 in %ymm1 (lanes 0..3).
# A signed 64-bit compare-swap is done with vpcmpgtq + vpblendvb (AVX2 has no
# packed signed 64-bit min/max), with a mask-fixup constant to flip min/max
# orientation per lane.
#
# Network stages:
#  1: (0,1)(2,3)(4,5)(6,7)
#  2: (0,2)(1,3)(4,6)(5,7)
#  3: (1,2)(5,6)
#  4: (0,4)(1,5)(2,6)(3,7)
#  5: (2,4)(3,5)
#  6: (1,2)(3,4)(5,6)

    .text
    .globl sort8
    .type  sort8, @function
    .p2align 4
sort8:
    movq    %rdi, %rax              # n
    shrq    $3, %rax                # number of 8-element groups
    movq    %rsi, %rdx              # pointer to a
    vmovdqa LC0(%rip), %ymm8        # {0,-1,0,-1}
    vmovdqa LC1(%rip), %ymm9        # {0,0,-1,-1}
    vmovdqa LC2(%rip), %ymm10       # {0,0,-1,0}
.Lloop:
    vmovdqu (%rdx), %ymm0           # x = e0 e1 e2 e3
    vmovdqu 32(%rdx), %ymm1         # y = e4 e5 e6 e7

    # ---- phase 1: (0,1) (2,3) / (4,5) (6,7) ----
    vpermq  $0xB1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm8, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
    vpermq  $0xB1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm8, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    # ---- phase 2: (0,2) (1,3) / (4,6) (5,7) ----
    vpermq  $0x4E, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
    vpermq  $0x4E, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm9, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    # ---- phase 3: (1,2) / (5,6) ----
    vpermq  $0xD8, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
    vpermq  $0xD8, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1

    # ---- phase 4: (0,4) (1,5) (2,6) (3,7)  [aligned lanes] ----
    vpcmpgtq %ymm1, %ymm0, %ymm2
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm4   # max per lane
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0   # min per lane
    vmovdqa  %ymm4, %ymm1

    # ---- phase 5: (2,4) (3,5)  [cross, X lane2<->Y lane0, X lane3<->Y lane1] ----
    vpermq  $0x40, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4   # min (lanes 2,3)
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5   # max (lanes 2,3)
    vpblendd $0xF0, %ymm4, %ymm0, %ymm0    # mins stay in x lanes 2,3
    vpermq  $0x3E, %ymm5, %ymm2            # [max(e2,e4), max(e3,e5), ...]
    vpblendd $0x03, %ymm2, %ymm1, %ymm1    # maxes go to y lanes 0,1

    # ---- phase 6: (1,2) / (5,6) / (3,4) ----
    vpermq  $0xD8, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm0
    vpermq  $0xD8, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor   %ymm10, %ymm3, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm1
    vpermq  $0x00, %ymm1, %ymm2            # t lane* = e4 (y lane0)
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4   # min (lane 3)
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5   # max (lane 3)
    vpblendd $0xC0, %ymm4, %ymm0, %ymm0    # min -> x lane3
    vpermq  $0xFF, %ymm5, %ymm2            # broadcast max(e3,e4)
    vpblendd $0x01, %ymm2, %ymm1, %ymm1    # max -> y lane0 only

    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    addq    $64, %rdx
    subq    $1, %rax
    jne     .Lloop

    vzeroupper
    ret
.Lend:
    .size sort8, .Lend-sort8

    .section .rodata
    .balign 32
LC0:    .quad 0, -1, 0, -1              # phase 1: lanes 1,3 must hold max
LC1:    .quad 0, 0, -1, -1              # phase 2: lanes 2,3 must hold max
LC2:    .quad 0, 0, -1, 0               # phases 3/6 (pairs (1,2),(5,6)): lane 2 holds max
