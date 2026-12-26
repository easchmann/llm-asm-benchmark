# ---------------------------------------------------------------------------
# sort8 - sort every consecutive group of 8 longs (int64) in place.
#
# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8), rsi = a
#
# Algorithm: Batcher's odd-even mergesort sorting network on 8 elements
# (19 compare-exchanges), executed with AVX2 ops on two YMM registers
# holding lanes 0..3 (lo = a[8g..8g+3]) and 4..7 (hi = a[8g+4..8g+7]).
# Every compare-exchange (min at the lower index, max at the higher
# index) is done with vpcmpgtq + vpblendvb / vpblendd.
#
# Register map:
#   ymm0 = lo lanes (a 0..3), ymm1 = hi lanes (a 4..7)
#   ymm2 = comparison mask, ymm3 = minima, ymm4 = maxima, ymm5 = scratch
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# Sort one 256-bit vector of four int64 lanes ascending.
# Comparators executed: (0,1) & (2,3) | (0,2) & (1,3) | (1,2)
#
# vpblendd immediate note: one bit per DWORD lane.  For
#   vpblendd $imm, %A, %B, %D   (bit=1 -> A, bit=0 -> B)
# qword lane i covers dword lanes 2i,2i+1 -> imm bits 2i,2i+1.
        .macro SORT4 v
        # stage 1: comparators (0,1) and (2,3)
        vpermq    $0xB1, \v, %ymm5           # t = swapped copy [1,0,3,2]
        vpcmpgtq  %ymm5, \v, %ymm2           # cmp = v > t
        vpblendvb %ymm2, %ymm5, \v, %ymm3    # pairwise minima [m,m,p,p]
        vpblendvb %ymm2, \v, %ymm5, %ymm4    # pairwise maxima [M,M,P,P]
        vpblendd  $0x33, %ymm3, %ymm4, \v    # [m, M, p, P]
        # stage 2: comparators (0,2) and (1,3)
        vpermq    $0x4E, \v, %ymm5           # t = [2,3,0,1]
        vpcmpgtq  %ymm5, \v, %ymm2
        vpblendvb %ymm2, %ymm5, \v, %ymm3    # minima
        vpblendvb %ymm2, \v, %ymm5, %ymm4    # maxima
        vpblendd  $0x0F, %ymm3, %ymm4, \v    # [min02, min13, max02, max13]
        # stage 3: comparator (1,2)
        vpermq    $0xD8, \v, %ymm5           # t = [0,2,1,3]
        vpcmpgtq  %ymm5, \v, %ymm2
        vpblendvb %ymm2, %ymm5, \v, %ymm3
        vpblendvb %ymm2, \v, %ymm5, %ymm4
        vpblendd  $0x0C, %ymm3, %ymm4, \v    # lane 1 = min(a1,a2), lane 2 = max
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
        vpblendd  $0xF0, %ymm3, %ymm0, %ymm0   # lo qword lanes 2,3 = minima
        vpermq    $0xEE, %ymm4, %ymm5          # t: lanes 0,1 = max(2,4),(3,5)
        vpblendd  $0x0F, %ymm5, %ymm1, %ymm1   # hi qword lanes 0,1 = maxima

        # ---- merge stage C3: comparators (3,4), (1,2), (5,6) ------------
        # (3,4): lo lane 3 vs hi lane 0
        vpermq    $0x54, %ymm1, %ymm5          # t: lane 3 = hi[0]
        vpcmpgtq  %ymm5, %ymm0, %ymm2          # cmp = lo > t (lane 3 used)
        vpblendvb %ymm2, %ymm5, %ymm0, %ymm3   # min
        vpblendvb %ymm2, %ymm0, %ymm5, %ymm4   # max
        vpblendd  $0xC0, %ymm3, %ymm0, %ymm0   # lo qword lane 3 = min
        vpermq    $0xFF, %ymm4, %ymm5          # broadcast max
        vpblendd  $0x03, %ymm5, %ymm1, %ymm1   # hi qword lane 0 = max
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
