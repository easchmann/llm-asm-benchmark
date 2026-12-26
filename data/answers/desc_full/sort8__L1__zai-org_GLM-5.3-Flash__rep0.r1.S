# void sort8(long n, long *a)
# Sorts each group of 8 consecutive 64-bit signed integers in a[] ascending.
# n is a positive multiple of 8. AT&T syntax, System V, AVX2 only.
# call-id: 440965

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# --- macro: sort the 4 qword lanes of register \q ascending -------------------
# network: CE(0,1) CE(2,3) | CE(0,2) CE(1,3) | CE(1,2)
# A compare-exchange is done by: permute a mating copy, vpcmpgtq to build the
# swap mask, then two vpblendvb to produce min/max, and vpblendd to deposit
# them in the right lanes.  (vpminsq/vpmaxsq are AVX-512 and illegal here.)
# scratch: ymm2 = mating copy, ymm3 = mins, ymm4 = maxs, ymm5 = swap mask
        .macro  SORT4 q
        # Stage 1: CE(0,1), CE(2,3)  -> [min01 max01 min23 max23]
        vpermq   $0xB1, \q, %ymm2          # [v1 v0 v3 v2]
        vpcmpgtq %ymm2, \q, %ymm5
        vpblendvb %ymm5, %ymm2, \q, %ymm3  # mins
        vpblendvb %ymm5, \q, %ymm2, %ymm4  # maxs
        vpblendd $0xAA, %ymm4, %ymm3, \q   # [min01 max01 min23 max23]

        # Stage 2: CE(0,2), CE(1,3)
        vpermq   $0x4E, \q, %ymm2          # [v2 v3 v0 v1]
        vpcmpgtq %ymm2, \q, %ymm5
        vpblendvb %ymm5, %ymm2, \q, %ymm3  # mins
        vpblendvb %ymm5, \q, %ymm2, %ymm4  # maxs
        vpblendd $0xCC, %ymm4, %ymm3, \q   # [t0 t1 t2 t3]

        # Stage 3: CE(1,2)  (lanes 0 and 3 are already final; min==max there)
        vpermq   $0x18, \q, %ymm2          # [t0 t2 t1 t3]
        vpcmpgtq %ymm2, \q, %ymm5
        vpblendvb %ymm5, %ymm2, \q, %ymm3  # mins (lanes 0,3 equal t0,t3)
        vpblendvb %ymm5, \q, %ymm2, %ymm4  # maxs (lanes 0,3 equal t0,t3)
        vpblendd $0x0F, %ymm3, %ymm4, \q   # [v0 u1 u2 v3]
        .endm

sort8:
        mov     %rdi, %rcx              # n
        shr     $3, %rcx                # number of groups = n / 8
        mov     %rsi, %rdx              # a
        test    %rcx, %rcx
        je      .Ldone

.Lloop:
        vmovdqu  (%rdx), %ymm0           # lanes: a0 a1 a2 a3
        vmovdqu  32(%rdx), %ymm1         # lanes: a4 a5 a6 a7

        SORT4    %ymm0                   # a0..a3 ascending
        SORT4    %ymm1                   # a4..a7 ascending

        vpermq   $0x1B, %ymm1, %ymm1     # reverse half 2 -> bitonic sequence
                                          # (a0 a1 a2 a3 a7 a6 a5 a4)

        # bitonic merge, round 1: CE(i, i+4); lanes align, no shuffle needed
        vpcmpgtq %ymm1, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm1, %ymm0, %ymm2   # mins
        vpblendvb %ymm4, %ymm0, %ymm1, %ymm3   # maxs
        vmovdqa  %ymm2, %ymm0
        vmovdqa  %ymm3, %ymm1

        # round 2: CE(0,2), CE(1,3) within each half
        vpermq   $0x4E, %ymm0, %ymm5
        vpcmpgtq %ymm5, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm5, %ymm0, %ymm2   # mins
        vpblendvb %ymm4, %ymm0, %ymm5, %ymm3   # maxs
        vpblendd $0xF0, %ymm3, %ymm2, %ymm0    # lanes 0,1 = min, 2,3 = max
        vpermq   $0x4E, %ymm1, %ymm5
        vpcmpgtq %ymm5, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm5, %ymm1, %ymm2
        vpblendvb %ymm4, %ymm1, %ymm5, %ymm3
        vpblendd $0xF0, %ymm3, %ymm2, %ymm1

        # round 3: CE(0,1), CE(2,3) within each half
        vpermq   $0xB1, %ymm0, %ymm5
        vpcmpgtq %ymm5, %ymm0, %ymm4
        vpblendvb %ymm4, %ymm5, %ymm0, %ymm2   # mins
        vpblendvb %ymm4, %ymm0, %ymm5, %ymm3   # maxs
        vpblendd $0xAA, %ymm3, %ymm2, %ymm0
        vpermq   $0xB1, %ymm1, %ymm5
        vpcmpgtq %ymm5, %ymm1, %ymm4
        vpblendvb %ymm4, %ymm5, %ymm1, %ymm2
        vpblendvb %ymm4, %ymm1, %ymm5, %ymm3
        vpblendd $0xAA, %ymm3, %ymm2, %ymm1

        vmovdqu  %ymm0, (%rdx)           # a[0..3] of the group
        vmovdqu  %ymm1, 32(%rdx)         # a[4..7] of the group

        add     $64, %rdx
        sub     $1, %rcx
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8
