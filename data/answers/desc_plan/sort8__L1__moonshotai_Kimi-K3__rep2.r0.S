# void sort8(long n, long *a)
#
# rdi = n  (positive multiple of 8)
# rsi = a  (base pointer, sorted in place, 8 longs per group)
#
# Each 64-byte group is loaded into two ymm registers and sorted entirely
# in registers with a fixed AVX2 sorting network (compare-exchanges built
# from vpcmpgtq + vblendvpd + vpermq + vpblendd; no data-dependent
# branches, no memory constants).
#
# Network per group:
#   1. sort elements 0..3 (ymm0) and 4..7 (ymm1) ascending (sort-4 network)
#   2. reverse ymm1; elementwise min/max with ymm0 -> bitonic lo / hi
#      halves with every lo element <= every hi element
#   3. bitonic-merge each half ascending; store lo to [p], hi to [p+32]
#
# Clobbers: rdx, rsi, rdi(read), ymm0-ymm6 -- all caller-saved; no stack
# frame, no callee-saved registers touched, no calls.

    .text
    .globl  sort8
    .type   sort8, @function

# Full-lane compare-exchange stage:
#   ymm2 = permute(reg, PERM)         (partner for every lane)
#   ymm5 = reg > ymm2                 (signed 64-bit mask)
#   ymm3 = min(reg, ymm2) per lane    (mask ? ymm2 : reg)
#   ymm4 = max(reg, ymm2) per lane    (mask ? reg : ymm2)
#   reg  = per-lane pick of mn/mx via BLEND immediate
.macro CE_ALL reg, perm, blend
    vpermq      $\perm, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm5
    vblendvpd   %ymm5, %ymm2, \reg, %ymm3
    vblendvpd   %ymm5, \reg, %ymm2, %ymm4
    vpblendd    $\blend, %ymm4, %ymm3, \reg
.endm

# Compare-exchange of lanes (1,2) only; lanes 0 and 3 pass through.
# Permute [0,2,1,3] = imm 0xD8; lane 1 gets min, lane 2 gets max.
.macro CE_MID reg
    vpermq      $0xD8, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm5
    vblendvpd   %ymm5, %ymm2, \reg, %ymm3     # mn
    vblendvpd   %ymm5, \reg, %ymm2, %ymm4     # mx
    vpblendd    $0x30, %ymm4, \reg, %ymm6     # inject max into lane 2
    vpblendd    $0x0C, %ymm3, %ymm6, \reg     # inject min into lane 1
.endm

# Sort the four qwords of \reg into ascending order
# (optimal 5-comparator network for 4 inputs).
.macro SORT4 reg
    CE_ALL  \reg, 0xB1, 0xCC      # CE(0,1)(2,3): perm [1,0,3,2]
    CE_ALL  \reg, 0x4E, 0xF0      # CE(0,2)(1,3): perm [2,3,0,1]
    CE_MID  \reg                  # CE(1,2)
.endm

# Merge a bitonic four-qword sequence in \reg into ascending order
# (min toward the lower lane).
.macro MERGE4 reg
    CE_ALL  \reg, 0x4E, 0xF0      # distance 2: CE(0,2)(1,3)
    CE_ALL  \reg, 0xB1, 0xCC      # distance 1: CE(0,1)(2,3)
.endm

sort8:
    movq    %rdi, %rdx
    andq    $-8, %rdx                 # whole groups only (n is a multiple of 8)
    leaq    (%rsi,%rdx,8), %rdx       # end pointer = a + 8*(n & -8)
    cmpq    %rsi, %rdx
    jbe     .Ldone                    # nothing to do

    .p2align 4
.Lloop:
    vmovdqu (%rsi), %ymm0             # elements 0..3 of the group
    vmovdqu 32(%rsi), %ymm1           # elements 4..7 of the group

    SORT4   %ymm0                     # low  half ascending
    SORT4   %ymm1                     # high half ascending

    vpermq  $0x1B, %ymm1, %ymm1       # ymm1 = [3,2,1,0] (descending)
    vpcmpgtq    %ymm1, %ymm0, %ymm5   # mask = ymm0 > ymm1 (signed)
    vblendvpd   %ymm5, %ymm1, %ymm0, %ymm4   # lo = elementwise min
    vblendvpd   %ymm5, %ymm0, %ymm1, %ymm1   # hi = elementwise max
    vmovdqa %ymm4, %ymm0              # lo -> ymm0 (all lo <= all hi, both bitonic)

    MERGE4  %ymm0                     # 4 smallest, ascending
    MERGE4  %ymm1                     # 4 largest,  ascending

    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi                 # next group
    cmpq    %rsi, %rdx
    ja      .Lloop

.Ldone:
    vzeroupper
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
