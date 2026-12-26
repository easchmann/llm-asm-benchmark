# ---------------------------------------------------------------------------
# sort8.S - AVX2 vectorized in-place 8-element sorting network for longs.
#
#     void sort8(long n, long *a)     /* rdi = n, rsi = a              */
#
# Sorts every 8-element block (n is a multiple of 8) with the classic
# optimal 19-comparator network:
#
#   (0,1)(2,3)(4,5)(6,7) | (0,2)(1,3)(4,6)(5,7) | (1,2)(5,6) |
#   (0,4)(3,7)(1,5)(2,6) | (1,4)(3,6) | (2,4)(3,5) | (3,4)
#
# The 19 comparators are regrouped into 7 stages.  All comparators inside
# a stage touch disjoint index pairs, hence they commute and may be applied
# in any order; stages are applied in the original network order, so the
# result is identical to the scalar reference.
#
# Per 8-element block the data is kept in two YMM registers:
#     ymm0 = X = v[0..3],  ymm1 = Y = v[4..7]
# Every compare-exchange is realized as
#     msk = vpcmpgtq(A, B)        (A > B, all-ones per lane)
#     dst = vpblendvb(msk, srcWhenTrue, srcWhenFalse)
# A compare-exchange (i,j) therefore becomes "min at index i, max at
# index j" applied to all 4 lanes at once.
#
# Requires AVX2 (plus vpermilpd from AVX).  No calls, no AVX-512.
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        movq    %rsi, %rdx              # rdx = current block pointer (a + g)
        leaq    (%rsi,%rdi,8), %rcx     # rcx = a + 8*n  (one-past-the-end)
        cmpq    %rcx, %rdx
        jae     .Ldone

.Lloop:
        vmovdqu (%rdx), %ymm0           # X = v[0..3]
        vmovdqu 32(%rdx), %ymm1         # Y = v[4..7]

# ---------------- stage 1: (0,1) (2,3) (4,5) (6,7) -----------------------
# Swap adjacent qwords inside each 128-bit half of X and of Y.
        vpermilpd $0x05, %ymm0, %ymm2       # T  = [x1 x0 x3 x2]
        vpcmpgtq  %ymm2, %ymm0, %ymm3       # m  = (x0>x1, _, x2>x3, _)
        vpermilpd $0x00, %ymm3, %ymm4       # m' = [m0 m0 m2 m2]  (pair conds)
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0    # X = m' ? T : X   (min,max,min,max)
        vpermilpd $0x05, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpermilpd $0x00, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1    # Y likewise for (4,5),(6,7)

# ---------------- stage 2: (0,2) (1,3) (4,6) (5,7) -----------------------
# Swap the two qwords across the 128-bit halves.
        vpermq $0x4E, %ymm0, %ymm2          # T = [x2 x3 x0 x1]
        vpcmpgtq %ymm2, %ymm0, %ymm3        # m = (x0>x2, x1>x3, x2>x0, x3>x1)
        vpermq $0x44, %ymm3, %ymm4          # m' = [m0 m1 m0 m1]
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0    # X with (0,2),(1,3)
        vpermq $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpermq $0x44, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1    # Y with (4,6),(5,7)

# ---------------- stage 3: (1,2) (5,6) -----------------------------------
        vpermq $0xD8, %ymm0, %ymm2          # T = [x0 x2 x1 x3]
        vpcmpgtq %ymm2, %ymm0, %ymm3        # m = (0, x1>x2, x2>x1, 0)
        vpermq $0xD4, %ymm3, %ymm4          # m' = [m0 m1 m1 m3] = [0 c c 0]
        vpblendvb %ymm4, %ymm2, %ymm0, %ymm0    # X = [x0, min, max, x3]
        vpermq $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpermq $0xD4, %ymm3, %ymm4
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1    # Y likewise for (5,6)

# ------- stage 4: (0,4) (3,7) (1,5) (2,6)  (all lanes cross X<->Y) --------
        vpcmpgtq %ymm1, %ymm0, %ymm3        # m = X > Y
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm2    # tmp = m ? Y : X = min
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1    # Y = m ? X : Y = max
        vmovdqa  %ymm2, %ymm0               # X = min

# ---------------- stage 5: (1,4) (3,6) -----------------------------------
# c = x1>y0, d = x3>y2.  min goes to X lanes 1,3; max to Y lanes 0,2.
        vpermq $0xF5, %ymm0, %ymm2          # A = [x1 x1 x3 x3]
        vpermq $0xA0, %ymm1, %ymm3          # B = [y0 y0 y2 y2]
        vpcmpgtq %ymm3, %ymm2, %ymm4        # msk = [c c d d]
        vpand  .LC1(%rip), %ymm4, %ymm5     # m'  = [0 c 0 d]
        vpblendvb %ymm5, %ymm3, %ymm0, %ymm0    # X lanes 1,3 get min (B has y0,y2 there)
        vpand  .LC2(%rip), %ymm4, %ymm5     # m'' = [c 0 d 0]
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm1    # Y lanes 0,2 get max (A has x1,x3 there)

# ---------------- stage 6: (2,4) (3,5) -----------------------------------
# c = x2>y0, d = x3>y1.  min to X lanes 2,3; max to Y lanes 0,1.
        vpermq $0xEE, %ymm0, %ymm2          # A = [x2 x3 x2 x3]
        vpermq $0x44, %ymm1, %ymm3          # B = [y0 y1 y0 y1]
        vpcmpgtq %ymm3, %ymm2, %ymm4        # msk = [c d c d]
        vpand  .LC3(%rip), %ymm4, %ymm5     # m'  = [0 0 c d]
        vpblendvb %ymm5, %ymm3, %ymm0, %ymm0    # X lanes 2,3 get min
        vpand  .LC4(%rip), %ymm4, %ymm5     # m'' = [c d 0 0]
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm1    # Y lanes 0,1 get max

# ---------------- stage 7: (3,4) -----------------------------------------
# c = x3>y0.  min to X lane 3; max to Y lane 0.
        vpermq $0xFF, %ymm0, %ymm2          # A = x3 broadcast
        vpermq $0x00, %ymm1, %ymm3          # B = y0 broadcast
        vpcmpgtq %ymm3, %ymm2, %ymm4        # msk = [c c c c]
        vpand  .LC5(%rip), %ymm4, %ymm5     # m'  = [0 0 0 c]
        vpblendvb %ymm5, %ymm3, %ymm0, %ymm0    # X lane 3 gets min
        vpand  .LC6(%rip), %ymm4, %ymm4     # m'' = [c 0 0 0]
        vpblendvb %ymm4, %ymm2, %ymm1, %ymm1    # Y lane 0 gets max

        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)
        addq    $64, %rdx
        cmpq    %rcx, %rdx
        jb      .Lloop

.Ldone:
        vzeroupper
        ret

        .size sort8, .-sort8

# 256-bit lane-select constants (all-ones = -1)
        .section .rodata
        .balign 32
.LC1:   .quad  0, -1,  0, -1
.LC2:   .quad -1,  0, -1,  0
.LC3:   .quad  0,  0, -1, -1
.LC4:   .quad -1, -1,  0,  0
.LC5:   .quad  0,  0,  0, -1
.LC6:   .quad -1,  0,  0,  0
