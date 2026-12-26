# void sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit signed integers in a[] ascending.
# n is a positive multiple of 8. AT&T syntax, System V, AVX2 only.
# call-id: 513727

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# ------------------------------------------------------------------
# macro: sort the 4 qword lanes of register \q ascending
# network: CE(0,1) CE(2,3) | CE(0,2) CE(1,3) | CE(1,2)
#
# A simultaneous CE of two pairs works as follows: build a mating copy
# with vpermq (each element replaced by its partner), vpcmpgtq for the
# swap mask, two vpblendvb to get a "mins" register and a "maxs"
# register (each min/max appears in BOTH lanes of its pair), then
# deposit min/max into their final lanes with vpblendvb driven by a
# CONSTANT control mask:
#   C13 (.Lc13, in %ymm15): ones at qword lanes 1,3  -> [min,max,min,max]
#   C23 (.Lc23, in %ymm14): ones at qword lanes 2,3  -> [min,min,max,max]
# scratch: %ymm2 mating copy, %ymm3 mins, %ymm4 maxs, %ymm5 swap mask
# ------------------------------------------------------------------
        .macro  SORT4 q
        # Stage 1: CE(0,1), CE(2,3)  -> [min01 max01 min23 max23]  (C13)
        vpermq    $0xB1, \q, %ymm2          # [v1 v0 v3 v2]
        vpcmpgtq  %ymm2, \q, %ymm5          # mask = v > partner
        vpblendvb %ymm5, %ymm2, \q, %ymm3   # mins  (duplicated per pair)
        vpblendvb %ymm5, \q, %ymm2, %ymm4   # maxs  (duplicated per pair)
        vpblendvb %ymm15, %ymm4, %ymm3, \q  # lane0=min01,1=max01,2=min23,3=max23

        # Stage 2: CE(0,2), CE(1,3)  -> [min02 min13 max02 max13]  (C23)
        vpermq    $0x4E, \q, %ymm2          # [v2 v3 v0 v1]
        vpcmpgtq  %ymm2, \q, %ymm5
        vpblendvb %ymm5, %ymm2, \q, %ymm3   # mins
        vpblendvb %ymm5, \q, %ymm2, %ymm4   # maxs
        vpblendvb %ymm14, %ymm4, %ymm3, \q  # lane0=min02,1=min13,2=max02,3=max13

        # Stage 3: CE(1,2)  -> [v0 min12 max12 v3]  (C23)
        vpermq    $0xD8, \q, %ymm2          # [v0 v2 v1 v3]
        vpcmpgtq  %ymm2, \q, %ymm5
        vpblendvb %ymm5, %ymm2, \q, %ymm3   # mins (lanes 0,3 equal v0,v3)
        vpblendvb %ymm5, \q, %ymm2, %ymm4   # maxs (lanes 0,3 equal v0,v3)
        vpblendvb %ymm14, %ymm4, %ymm3, \q  # lane0=v0,1=min12,2=max12,3=v3
        .endm

sort8:
        mov     %rdi, %rcx              # n
        shr     $3, %rcx                # number of groups = n / 8
        mov     %rsi, %rdx              # a
        test    %rcx, %rcx
        je      .Ldone

        # build the two constant control masks
        # C23: bytes of qword lanes 0,1 = 0, lanes 2,3 = 0xFF
        # C13: bytes of qword lanes 0,2 = 0, lanes 1,3 = 0xFF
        vpxor     %ymm12, %ymm12, %ymm12     # zero
        vpcmpeqq  %ymm13, %ymm13, %ymm13     # all ones
        vpblendd  $0x0F, %ymm12, %ymm13, %ymm14   # C23 = [0,0,1,1]
        vpblendd  $0x33, %ymm12, %ymm13, %ymm15   # C13 = [0,1,0,1]

.Lloop:
        vmovdqu  (%rdx), %ymm0           # lanes: a0 a1 a2 a3
        vmovdqu  32(%rdx), %ymm1         # lanes: a4 a5 a6 a7

        SORT4    %ymm0                   # a0..a3 ascending
        SORT4    %ymm1                   # a4..a7 ascending

        vpermq   $0x1B, %ymm1, %ymm1     # reverse half 2 -> bitonic sequence
                                          # (a0 a1 a2 a3 a7 a6 a5 a4)

        # bitonic merge, round 1: CE(i, i+4); lanes align, no shuffle needed.
        # mins go to the low half, maxs to the high half.
        vpcmpgtq %ymm1, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm1, %ymm0, %ymm2   # mins
        vpblendvb %ymm5, %ymm0, %ymm1, %ymm3   # maxs
        vmovdqa  %ymm2, %ymm0
        vmovdqa  %ymm3, %ymm1

        # round 2: CE(0,2), CE(1,3) within each half  -> C23
        vpermq   $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   # mins
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   # maxs
        vpblendvb %ymm14, %ymm4, %ymm3, %ymm0
        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendvb %ymm14, %ymm4, %ymm3, %ymm1

        # round 3: CE(0,1), CE(2,3) within each half  -> C13
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   # mins
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   # maxs
        vpblendvb %ymm15, %ymm4, %ymm3, %ymm0
        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendvb %ymm15, %ymm4, %ymm3, %ymm1

        vmovdqu  %ymm0, (%rdx)           # a[0..3] of the group
        vmovdqu  %ymm1, 32(%rdx)         # a[4..7] of the group

        add     $64, %rdx
        sub     $1, %rcx
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8
