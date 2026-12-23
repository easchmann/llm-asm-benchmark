# =============================================================================
# sort8(long n, long *a)  --  GNU as, AT&T syntax, x86-64 System V, AVX2
#
# Sorts a[] in place, group by group: for each g, the 8 elements
# a[8g+0..8g+7] are rearranged into ascending order.
#
# NOTE / FIX vs. the original plan:
# The plan proposed the uniform network  d1,d2,d1,d4,d2,d1  with every
# comparator directed "min to the lower index".  That network does NOT sort
# (0-1 counterexample: input 0,0,0,1,1,1,1,1-pattern such as
# 0 0 0 100 | 1 2 3 4 ends as 0 0 0 4 | 1 2 3 100).  A uniform direction is
# only valid for the *bitonic merge*, not for the descending-sorted half.
# The code below therefore implements Batcher's bitonic sorting network for
# 8 elements with the correct per-position directions, which sorts by the
# 0-1 principle:
#
#   stage 1 (d=1): (0,1)+  (2,3)-  (4,5)-  (6,7)+
#   stage 2 (d=2): (0,2)+  (1,3)+  (4,6)-  (5,7)-
#   stage 3 (d=1): (0,1)+  (2,3)+  (4,5)-  (6,7)-
#   stage 4 (d=4): (0,4)+  (1,5)+  (2,6)+  (3,7)+      (bitonic half-cleaner)
#   stage 5 (d=2): (0,2)+  (1,3)+  (4,6)+  (5,7)+
#   stage 6 (d=1): (0,1)+  (2,3)+  (4,5)+  (6,7)+
#
# '+' = min to lower element index, '-' = max to lower element index.
# ('-' comparators are simply the same min/max hardware with the results
# routed to the opposite lanes via the vpblendd immediate.)
#
# Register layout inside one group (64 bytes = 2 x 256-bit vectors):
#   ymm0 = L = elements 0..3   (qword lane i = element i)
#   ymm1 = H = elements 4..7   (qword lane i = element 4+i)
#
# 64-bit signed min/max is emulated as
#   m  = vpcmpgtq(x, y)                 all-ones per lane where x > y
#   mn = vpblendvb(m: y else x)         per-pair minimum (min in both lanes)
#   mx = vpblendvb(m: x else y)         per-pair maximum
# followed by one vpblendd selecting mn/mx into the right lanes (the
# direction of each comparator is encoded in the vpblendd immediate only,
# so all stages are fully bit-parallel and branch-free).
# =============================================================================

        .text
        .globl  sort8
        .type   sort8, @function

sort8:
        shl     $3, %rdi                # rdi = n * 8 (byte count)
        lea     (%rsi,%rdi), %rdx       # rdx = end = a + n*8 (bytes)

.Lloop:
        vmovdqu 0(%rsi), %ymm0          # L = a[8g   .. 8g+3]
        vmovdqu 32(%rsi), %ymm1         # H = a[8g+4 .. 8g+7]

        # ---- stage 1, distance 1: L: (0,1)+ (2,3)-   H: (4,5)- (6,7)+
        vpermq   $0xB1, %ymm0, %ymm2    # [e1,e0,e3,e2]
        vpcmpgtq %ymm2, %ymm0, %ymm3    # m = L > perm
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4   # mn = per-pair min
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5   # mx = per-pair max
        vpblendd $0x3C, %ymm5, %ymm4, %ymm0    # [min01, max01, max23, min23]

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0xC3, %ymm5, %ymm4, %ymm1    # [max45, min45, min67, max67]

        # ---- stage 2, distance 2: L: (0,2)+ (1,3)+   H: (4,6)- (5,7)-
        vpermq   $0x4E, %ymm0, %ymm2    # [e2,e3,e0,e1]
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm0    # [min02, min13, max02, max13]

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0x0F, %ymm5, %ymm4, %ymm1    # [max46, max57, min46, min57]

        # ---- stage 3, distance 1: L: (0,1)+ (2,3)+   H: (4,5)- (6,7)-
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm0    # [min01, max01, min23, max23]

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0x33, %ymm5, %ymm4, %ymm1    # [max45, min45, max67, min67]

        # ---- stage 4, distance 4: (0,4)+ (1,5)+ (2,6)+ (3,7)+
        #     all ascending: min stays in L, max goes to H; no permutation.
        vpcmpgtq %ymm1, %ymm0, %ymm3    # m = L > H
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm2   # min(L,H) -> temp
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1   # max(L,H) -> H (ymm0 still orig)
        vmovdqa  %ymm2, %ymm0

        # ---- stage 5, distance 2: (0,2)+ (1,3)+ (4,6)+ (5,7)+  (all '+')
        vpermq   $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm0

        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm1

        # ---- stage 6, distance 1: (0,1)+ (2,3)+ (4,5)+ (6,7)+  (all '+')
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm0

        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
        vpblendd $0xCC, %ymm5, %ymm4, %ymm1

        # ---- write the sorted group back
        vmovdqu %ymm0, 0(%rsi)
        vmovdqu %ymm1, 32(%rsi)

        add     $64, %rsi               # next group (8 elements * 8 bytes)
        cmp     %rdx, %rsi
        jb      .Lloop

        vzeroupper
        ret

        .size   sort8, .-sort8

# Notes:
#  - vpblendvb AT&T order: vpblendvb %mask, %if_one, %if_zero, %dst.
#  - vpblendd AT&T order:  vpblendd $imm, %if_one, %if_zero, %dst; since the
#    compare mask occupies whole qwords, the qword-pair lane choice made by
#    the dword-granular immediate always picks a consistent value.
#  - vpcmpgtq is signed 64-bit, so negative values (incl. INT64_MIN) sort
#    correctly; equal elements are handled without special cases.
#  - Unaligned loads/stores: alignment of a is not guaranteed, and
#    correctness never depends on it.
#  - n is a positive multiple of 8: the loop runs exactly n/8 times, no
#    scalar tail exists, no constant sizes are assumed anywhere.
