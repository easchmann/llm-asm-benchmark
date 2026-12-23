# void sort8(long n, long *a)
# Sorts each group of 8 consecutive longs of a[] into ascending order.
#
# Strategy: load one group (8 x int64) into two YMM registers
#   ymm0 = a[g*8+0..3]   ("L", lanes 0..3)
#   ymm1 = a[g*8+4..7]   ("H", lanes 0..3)
# and run the classic bitonic sorting network for 8 elements (6 stages).
#
# Every comparator (x,y) is realized as:
#   min = y ^ ((x ^ y) & M),  max = x ^ ((x ^ y) & M),  where M = (y > x)
# (vpcmpgtq yields an all-ones/all-zeros qword mask, so the AND/OR trick
# works without the need of variable blends).
# Comparators inside one register use a VPERMQ that swaps the two involved
# qword lanes; comparing a register against its swapped copy and selecting
# the needed lanes with VPBLENDD implements two comparators at once.
#
# Bitonic network (a = ascending, d = descending comparator):
#   S1: (0,1)a (2,3)d (4,5)a (6,7)d
#   S2: (0,2)a (1,3)a (4,6)d (5,7)d
#   S3: (0,1)a (2,3)a (4,5)d (6,7)d
#   S4: (0,4)a (1,5)a (2,6)a (3,7)a     (pure cross-register: min->L, max->H)
#   S5: (0,2)a (1,3)a (4,6)a (5,7)a
#   S6: (0,1)a (2,3)a (4,5)a (6,7)a
#
# Register map:
#   ymm0 = L (elements 0..3)   ymm1 = H (elements 4..7)
#   ymm2 = permuted copy (t)   ymm3 = scratch (d / max result)
#   ymm4 = min result          ymm5 = compare mask

    .text
    .globl sort8
    .type  sort8, @function
    .p2align 4
sort8:
    movq    %rdi, %rax              # n
    shlq    $3, %rax                # n * 8 bytes (n elements, 8 bytes each)
    leaq    (%rsi,%rax), %rdx       # end pointer = a + n*8 bytes
    testq   %rdi, %rdi
    je      .Ldone

.Lloop:
    vmovdqu (%rsi), %ymm0           # L = a[g*8+0..3]
    vmovdqu 32(%rsi), %ymm1         # H = a[g*8+4..7]

    # ---------------- Stage 1: (0,1)a (2,3)d / (4,5)a (6,7)d ----------------
    vpermq    $0xB1, %ymm0, %ymm2   # t = swap lanes 0<->1, 2<->3
    vpcmpgtq  %ymm0, %ymm2, %ymm5   # M = (t > L)
    vpxor     %ymm0, %ymm2, %ymm3   # d = t ^ L
    vpand     %ymm5, %ymm3, %ymm3   # d &= M
    vpxor     %ymm3, %ymm2, %ymm4   # mn = lane-wise min
    vpxor     %ymm3, %ymm0, %ymm3   # mx = lane-wise max
    vpblendd  $0x3C, %ymm3, %ymm4, %ymm0   # lanes 1,2 from max, 0,3 from min

    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm1, %ymm2, %ymm5
    vpxor     %ymm1, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm1, %ymm3
    vpblendd  $0x3C, %ymm3, %ymm4, %ymm1

    # ---------------- Stage 2: (0,2)a (1,3)a / (4,6)d (5,7)d ----------------
    vpermq    $0x4E, %ymm0, %ymm2   # t = [2,3,0,1]
    vpcmpgtq  %ymm0, %ymm2, %ymm5
    vpxor     %ymm0, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm0, %ymm3
    vpblendd  $0xF0, %ymm3, %ymm4, %ymm0   # lanes 2,3 from max

    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm1, %ymm2, %ymm5
    vpxor     %ymm1, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm1, %ymm3
    vpblendd  $0x0F, %ymm3, %ymm4, %ymm1   # lanes 0,1 from max (descending)

    # ---------------- Stage 3: (0,1)a (2,3)a / (4,5)d (6,7)d ----------------
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm0, %ymm2, %ymm5
    vpxor     %ymm0, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm0, %ymm3
    vpblendd  $0xCC, %ymm3, %ymm4, %ymm0   # lanes 1,3 from max

    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm1, %ymm2, %ymm5
    vpxor     %ymm1, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm1, %ymm3
    vpblendd  $0x33, %ymm3, %ymm4, %ymm1   # lanes 0,2 from max (descending)

    # ---------------- Stage 4: (0,4)a (1,5)a (2,6)a (3,7)a ------------------
    # Cross-register comparators with aligned lanes: whole-vector min/max.
    vpcmpgtq  %ymm0, %ymm1, %ymm5   # M = (H > L)
    vpxor     %ymm0, %ymm1, %ymm3   # d = L ^ H
    vpand     %ymm5, %ymm3, %ymm3   # d &= M
    vpxor     %ymm3, %ymm1, %ymm2   # min -> goes to lower elements (L)
    vpxor     %ymm3, %ymm0, %ymm4   # max -> goes to higher elements (H)
    vmovdqa   %ymm2, %ymm0
    vmovdqa   %ymm4, %ymm1

    # ---------------- Stage 5: (0,2)a (1,3)a / (4,6)a (5,7)a ----------------
    vpermq    $0x4E, %ymm0, %ymm2
    vpcmpgtq  %ymm0, %ymm2, %ymm5
    vpxor     %ymm0, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm0, %ymm3
    vpblendd  $0xF0, %ymm3, %ymm4, %ymm0

    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm1, %ymm2, %ymm5
    vpxor     %ymm1, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm1, %ymm3
    vpblendd  $0xF0, %ymm3, %ymm4, %ymm1

    # ---------------- Stage 6: (0,1)a (2,3)a / (4,5)a (6,7)a ----------------
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm0, %ymm2, %ymm5
    vpxor     %ymm0, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm0, %ymm3
    vpblendd  $0xCC, %ymm3, %ymm4, %ymm0

    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm1, %ymm2, %ymm5
    vpxor     %ymm1, %ymm2, %ymm3
    vpand     %ymm5, %ymm3, %ymm3
    vpxor     %ymm3, %ymm2, %ymm4
    vpxor     %ymm3, %ymm1, %ymm3
    vpblendd  $0xCC, %ymm3, %ymm4, %ymm1

    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)
    addq    $64, %rsi               # next group (8 longs = 64 bytes)
    cmpq    %rdx, %rsi
    jb      .Lloop

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
