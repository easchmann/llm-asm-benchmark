/*
 * sort8.S  --  void sort8(long n, long *a)
 *
 * Sorts each consecutive group of 8 longs (64-bit signed) of a[] into
 * ascending order, in place.  n (rdi) is a positive multiple of 8, a (rsi).
 *
 * Method: an in-register bitonic sorting network over the 8 elements of a
 * group.  Elements x0..x3 live in the qword lanes of %ymm0 ("lower half"),
 * x4..x7 in %ymm1 ("upper half").  A compare-exchange of two qword lanes is
 * done by building two permuted copies of the register (one holding the
 * low-index element, one the high-index element of each pair), comparing
 * with vpcmpgtq and writing min/max back with vpblendvb / vpblendd.
 *
 * Network (standard bitonic sort of 8 elements):
 *   st1 : pairs (0,1)asc (2,3)desc | (4,5)desc (6,7)asc   -> bitonic halves
 *   st2a: (0,2),(1,3)  st2b: (0,1),(2,3)                  -> halves sorted
 *   st3 : (i, i+4) for i=0..3 (min -> lower half)          -> cross merge
 *   st4a: (0,2),(1,3)  st4b: (0,1),(2,3) (both halves asc) -> sorted
 * Every eight elements cost ~70 instructions; no calls, AVX2 only.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
 */
    .text
    .p2align 4
    .globl  sort8
    .type   sort8, @function

# ---- helper conventions -----------------------------------------------------
# vpblendvb %m, %a, %b, %d   ->  d[i] = m_set ? a[i] : b[i]   (a = 3rd intel, b = 2nd)
# vpblendd  $imm, %t, %f, %d ->  d[i] = imm_bit ? t[i] : f[i]
# vpcmpgtq  %b, %a, %m       ->  m = (a > b) per qword

sort8:
    lea     (%rsi,%rdi,8), %rdx      # rdx = a + 8*n   (end pointer; n % 8 == 0)
    mov     %rsi, %rcx               # rcx = current group (64 bytes)

.Lloop:
    vmovdqu (%rcx), %ymm0            # ymm0 = x0 x1 x2 x3
    vmovdqu 32(%rcx), %ymm1          # ymm1 = x4 x5 x6 x7

    # ---- stage 1: sort pairs (min/max per lane in ymm5/ypmm4 = ymm4/ymm5)
    vpunpcklqdq %ymm0, %ymm0, %ymm2  # ymm2 = e0 e0 e2 e2
    vpermq      $0xF5, %ymm0, %ymm3  # ymm3 = e1 e1 e3 e3
    vpcmpgtq    %ymm3, %ymm2, %ymm6  # ymm6 = (ymm2 > ymm3)
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4   # ymm4 = mins  (mn01,mn01,mn23,mn23)
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5   # ymm5 = maxes (mx01,mx01,mx23,mx23)
    vpblendd    $0x3C, %ymm5, %ymm4, %ymm0   # ymm0 = [mn01, mx01, mx23, mn23]

    vpunpcklqdq %ymm1, %ymm1, %ymm2
    vpermq      $0xF5, %ymm1, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xC3, %ymm5, %ymm4, %ymm1   # ymm1 = [mx45, mn45, mn67, mx67]

    # ---- stage 2a: compare (0,2),(1,3)
    vpermq      $0x44, %ymm0, %ymm2  # ymm2 = e0 e1 e0 e1
    vpermq      $0xEE, %ymm0, %ymm3  # ymm3 = e2 e3 e2 e3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4   # ymm4 = [mn02,mn13,mn02,mn13]
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5   # ymm5 = [mx02,mx13,mx02,mx13]
    vpblendd    $0xF0, %ymm5, %ymm4, %ymm0   # ymm0 = [mn02, mn13, mx02, mx13]

    vpermq      $0x44, %ymm1, %ymm2
    vpermq      $0xEE, %ymm1, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0x0F, %ymm5, %ymm4, %ymm1   # ymm1 = [mx02, mx13, mn02, mn13]

    # ---- stage 2b: compare (0,1),(2,3); min -> lower lane
    vpunpcklqdq %ymm0, %ymm0, %ymm2
    vpermq      $0xF5, %ymm0, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xCC, %ymm5, %ymm4, %ymm0   # ymm0 = x0..x3 ascending

    vpunpcklqdq %ymm1, %ymm1, %ymm2
    vpermq      $0xF5, %ymm1, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0x33, %ymm5, %ymm4, %ymm1   # ymm1 = x4..x7 descending

    # ---- stage 3: compare (i, i+4): min -> ymm0, max -> ymm1 (same lane)
    vpcmpgtq    %ymm1, %ymm0, %ymm6  # ymm6 = (ymm0 > ymm1)
    vpblendvb   %ymm6, %ymm1, %ymm0, %ymm4   # ymm4 = min = c ? ymm1 : ymm0
    vpblendvb   %ymm6, %ymm0, %ymm1, %ymm1   # ymm1 = max = c ? ymm0 : ymm1
    vmovdqa     %ymm4, %ymm0

    # ---- stage 4a: compare (0,2),(1,3), both halves ascending
    vpermq      $0x44, %ymm0, %ymm2
    vpermq      $0xEE, %ymm0, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xF0, %ymm5, %ymm4, %ymm0

    vpermq      $0x44, %ymm1, %ymm2
    vpermq      $0xEE, %ymm1, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xF0, %ymm5, %ymm4, %ymm1

    # ---- stage 4b: compare (0,1),(2,3), both halves ascending
    vpunpcklqdq %ymm0, %ymm0, %ymm2
    vpermq      $0xF5, %ymm0, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xCC, %ymm5, %ymm4, %ymm0

    vpunpcklqdq %ymm1, %ymm1, %ymm2
    vpermq      $0xF5, %ymm1, %ymm3
    vpcmpgtq    %ymm3, %ymm2, %ymm6
    vpblendvb   %ymm6, %ymm3, %ymm2, %ymm4
    vpblendvb   %ymm6, %ymm2, %ymm3, %ymm5
    vpblendd    $0xCC, %ymm5, %ymm4, %ymm1

    # ---- store group and advance
    vmovdqu %ymm0, (%rcx)
    vmovdqu %ymm1, 32(%rcx)
    add     $64, %rcx
    cmp     %rdx, %rcx
    jne     .Lloop
    vzeroupper
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
