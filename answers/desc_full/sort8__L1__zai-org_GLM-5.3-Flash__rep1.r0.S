# void sort8(long n, long *a)
# Sorts each group of 8 consecutive longs of a[] into ascending order.
# Bitonic sorting network for 8 elements, vectorized with AVX2.
#
# Per group of 8:
#   ymm0 = a[0..3]  (qword lane i = element i)
#   ymm1 = a[4..7]  (qword lane i = element 4+i)
#
# Comparator stages (bitonic network, final direction ascending):
#   S1 : (0,1)asc (2,3)desc (4,5)asc (6,7)desc          (adjacent pairs)
#   S2a: (0,2)asc (1,3)asc (4,6)desc (5,7)desc          (distance 2)
#   S2b: (0,1)asc (2,3)asc (4,5)desc (6,7)desc          (adjacent pairs)
#        after S1..S2b: a[0..3] asc-sorted, a[4..7] desc-sorted
#   S3 : (0,4)asc (1,5)asc (2,6)asc (3,7)asc            (distance 4, cross-register)
#   S4 : (0,2)asc (1,3)asc (4,6)asc (5,7)asc            (distance 2)
#   S5 : (0,1)asc (2,3)asc (4,5)asc (6,7)asc            (adjacent pairs)
#
# Each stage: lane-aligned min/max via vpcmpgtq + vpblendvb, with
# vpermq/vperm2i128/vpunpcklqdq used to fold the ordering permutations.
#
# ilsveel temps: ymm2 = shuffled copy, ymm3 = comparison mask,
#                ymm4 = per-lane min, ymm5 = per-lane max

    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    # rdi = n, rsi = a  (System V ABI)
    movq    %rdi, %rax
    shrq    $3, %rax            # number of 8-element groups
    testq   %rax, %rax
    je      .Ldone

.Lloop:
    vmovdqu (%rsi),  %ymm0      # A = a[g*8+0 .. g*8+3]
    vmovdqu 32(%rsi), %ymm1     # B = a[g*8+4 .. g*8+7]

    # ---------------- S1: adjacent pairs, (0,1)asc (2,3)desc | (4,5)asc (6,7)desc
    vpermq      $0xB1, %ymm0, %ymm2         # [a1,a0,a3,a2]
    vpcmpgtq    %ymm2, %ymm0, %ymm3         # mask = a_i > partner_i
    vpblendvb   %ymm3, %ymm2, %ymm0, %ymm4  # min per pair
    vpblendvb   %ymm3, %ymm0, %ymm2, %ymm5  # max per pair
    vpunpcklqdq %ymm5, %ymm4, %ymm2         # [m0,M0,m2,M2]
    vpermq      $0xB4, %ymm2, %ymm0         # [m0,M0,M2,m2]  (pair 2,3 desc)

    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb   %ymm3, %ymm1, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm2
    vpermq      $0xB4, %ymm2, %ymm1

    # ---------------- S2a: distance 2, (0,2)asc (1,3)asc | (4,6)desc (5,7)desc
    vpermq      $0x4E, %ymm0, %ymm2         # [a2,a3,a0,a1]
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm0, %ymm4  # min
    vpblendvb   %ymm3, %ymm0, %ymm2, %ymm5  # max
    vperm2i128  $0x20, %ymm5, %ymm4, %ymm0  # [minlo, maxlo] -> asc

    vpermq      $0x4E, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb   %ymm3, %ymm1, %ymm2, %ymm5
    vperm2i128  $0x20, %ymm4, %ymm5, %ymm1  # [maxlo, minlo] -> desc

    # ---------------- S2b: adjacent, (0,1)asc (2,3)asc | (4,5)desc (6,7)desc
    vpermq      $0xB1, %ymm0, %ymm2         # [a1,a0,a3,a2]
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm0, %ymm4  # min
    vpblendvb   %ymm3, %ymm0, %ymm2, %ymm5  # max
    vpunpcklqdq %ymm5, %ymm4, %ymm0         # [m0,M0,m2,M2] asc

    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb   %ymm3, %ymm1, %ymm2, %ymm5
    vpunpcklqdq %ymm4, %ymm5, %ymm1         # [M0,m0,M2,m2] desc

    # Now a[0..3] ascending, a[4..7] descending -> whole group bitonic.

    # ---------------- S3: distance 4, (0,4)asc (1,5)asc (2,6)asc (3,7)asc
    vpcmpgtq    %ymm1, %ymm0, %ymm3         # mask = a_i > a_{i+4}
    vpblendvb   %ymm3, %ymm1, %ymm0, %ymm4  # min -> first half
    vpblendvb   %ymm3, %ymm0, %ymm1, %ymm5  # max -> second half
    vmovdqa     %ymm4, %ymm0
    vmovdqa     %ymm5, %ymm1

    # ---------------- S4: distance 2, all ascending
    vpermq      $0x4E, %ymm0, %ymm2
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb   %ymm3, %ymm0, %ymm2, %ymm5
    vperm2i128  $0x20, %ymm5, %ymm4, %ymm0

    vpermq      $0x4E, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb   %ymm3, %ymm1, %ymm2, %ymm5
    vperm2i128  $0x20, %ymm5, %ymm4, %ymm1

    # ---------------- S5: adjacent, all ascending
    vpermq      $0xB1, %ymm0, %ymm2
    vpcmpgtq    %ymm2, %ymm0, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb   %ymm3, %ymm0, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm0

    vpermq      $0xB1, %ymm1, %ymm2
    vpcmpgtq    %ymm2, %ymm1, %ymm3
    vpblendvb   %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb   %ymm3, %ymm1, %ymm2, %ymm5
    vpunpcklqdq %ymm5, %ymm4, %ymm1

    # store sorted group
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    subq    $1, %rax
    jnz     .Lloop

.Ldone:
    vzeroupper
    ret
    .size   sort8, .-sort8
