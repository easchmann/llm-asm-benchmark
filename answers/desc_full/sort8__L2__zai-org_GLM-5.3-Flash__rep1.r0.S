# ---------------------------------------------------------------------------
# sort8 - sort every consecutive group of 8 longs (int64) in place.
#
# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
#
# Algorithm: Batcher's odd-even mergesort sorting network on 8 elements
# (19 compare-exchanges), executed with SSE/AVX2 ops on two YMM registers
# holding lanes 0..3 (lo) and 4..7 (hi).  Every compare-exchange (min at the
# lower index, max at the higher index) is done with vpcmpgtq + vpblendvb /
# vpblendd.  No external calls, no data tables.
#
# Register map:
#   ymm0 = lo lanes (a 0..3), ymm1 = hi lanes (a 4..7)
#   ymm2 = comparison mask, ymm3 = minima, ymm4 = maxima, ymm5 = shuffles
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# Sort one 256-bit vector of four int64 lanes ascending.
# Comparators executed: (0,1) & (2,3) | (0,2) & (1,3) | (1,2)
        .macro SORT4 v
        # stage 1: comparators (0,1) and (2,3)
        vpermq    $0xB1, \v, %ymm5           # t = swapped copy [1,0,3,2]
        vpcmpgtq  %ymm5, \v, %ymm2           # cmp = v > t
        vpblendvb %ymm2, %ymm5, \v, %ymm3    # pairwise minima (both lanes)
        vpblendvb %ymm2, \v, %ymm5, %ymm4    # pairwise maxima (both lanes)
        vpblendd  $0x33, %ymm3, %ymm4, \v    # quad lanes 0,2 = min, 1,3 = max
        # stage 2: comparators (0,2) and (1,3)
        vpermq    $0x4E, \v, %ymm5           # t = [2,3,0,1]
        vpcmpgtq  %ymm5, \v, %ymm2
        vpblendvb %ymm2, %ymm5, \v, %ymm3
        vpblendvb %ymm2, \v, %ymm5, %ymm4
        vpblendd  $0x0F, %ymm3, %ymm4, \v    # quad lanes 0,1 = min, 2,3 = max
        # stage 3: comparator (1,2)
        vpermq    $0xD8, \v, %ymm5           # t = [0,2,1,3]
        vpcmpgtq  %ymm5, \v, %ymm2
        vpblendvb %ymm2, %ymm5, \v, %ymm3
        vpblendvb %ymm2, \v, %ymm5, %ymm4
        vpblendd  $0x0C, %ymm3, %ymm4, \v    # quad lane 1 = min, rest = max
        .endm

sort8:
        mov     %rdi, %rcx
        shr     $3, %rcx                 # number of 8-element groups (n/8)
        test    %rcx, %rcx
        jz      .Ldone

.Lloop:
        vmovdqu  (%rsi), %ymm0           # lo = a[g..g+3]
        vmovdqu 32(%rsi), %ymm1          # hi = a[g+4..g+7]

        SORT4    %ymm0                   # sort elements 0..3
        SORT4    %ymm1                   # sort elements 4..7

        # ---- merge stage C1: comparators (0,4),(1,5),(2,6),(3,7) --------
        # both halves sorted -> elementwise min/max pairs lines up exactly
        vpcmpgtq  %ymm1, %ymm0, %ymm2          # cmp = lo > hi
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm3   # minima
        vpblendvb %ymm2, %ymm0, %ymm1, %ymm1   # hi = maxima
        vmovdqa   %ymm3, %ymm0                 # lo = minima

        # ---- merge stage C2: comparators (2,4) and (3,5) ----------------
        # pair lo lane2 with hi lane0 and lo lane3 with hi lane1 by
        # aligning hi[0],hi[1] into lanes 2,3 of a temporary
        vpermq    $0x44, %ymm1, %ymm5          # t: lanes 2,3 = hi[0],hi[1]
        vpcmpgtq  %ymm5, %ymm0, %ymm2          # cmp = lo > t (lanes 2,3 used)
        vpblendvb %ymm2, %ymm5, %ymm0, %ymm3   # minima (lanes 2,3)
        vpblendvb %ymm2, %ymm0, %ymm5, %ymm4   # maxima (lanes 2,3)
        vpblendd  $0x30, %ymm3, %ymm0, %ymm0   # lo quad lanes 2,3 = min
        vpermq    $0xEE, %ymm4, %ymm5          # t: lanes 0,1 = max(2,4),(3,5)
        vpblendd  $0x0F, %ymm5, %ymm1, %ymm1   # hi quad lanes 0,1 = max

        # ---- merge stage C3: comparators (3,4), (1,2), (5,6) ------------
        # (3,4): lo lane 3 vs hi lane 0
        vpermq    $0x54, %ymm1, %ymm5          # t: lane 3 = hi[0]
        vpcmpgtq  %ymm5, %ymm0, %ymm2          # cmp = lo > t (lane 3 used)
        vpblendvb %ymm2, %ymm5, %ymm0, %ymm3   # min
        vpblendvb %ymm2, %ymm0, %ymm5, %ymm4   # max
        vpblendd  $0xC0, %ymm3, %ymm0, %ymm0   # lo quad lane 3 = min
        vpermq    $0xFF, %ymm4, %ymm5          # broadcast max
        vpblendd  $0x03, %ymm5, %ymm1, %ymm1   # hi quad lane 0 = max
        # (1,2): within lo
        vpermq    $0xD8, %ymm0, %ymm5
        vpcmpgtq  %ymm5, %ymm0, %ymm2
        vpblendvb %ymm2, %ymm5, %ymm0, %ymm3
        vpblendvb %ymm2, %ymm0, %ymm5, %ymm4
        vpblendd  $0x0C, %ymm3, %ymm4, %ymm0
        # (5,6): within hi
        vpermq    $0xD8, %ymm1, %ymm5
        vpcmpgtq  %ymm5, %ymm1, %ymm2
        vpblendvb %ymm2, %ymm5, %ymm1, %ymm3
        vpblendvb %ymm2, %ymm1, %ymm5, %ymm4
        vpblendd  $0x0C, %ymm3, %ymm4, %ymm1

        vmovdqu  %ymm0, (%rsi)
        vmovdqu  %ymm1, 32(%rsi)
        add      $64, %rsi
        dec      %rcx
        jnz      .Lloop

.Ldone:
        vzeroupper
        ret

        .size sort8, .-sort8
