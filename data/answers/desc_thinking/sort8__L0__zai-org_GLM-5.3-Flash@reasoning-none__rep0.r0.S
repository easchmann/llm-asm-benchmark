# ---------------------------------------------------------------------------
# sort8.S — GNU as, AT&T syntax, x86-64 Linux, System V ABI.
#
#   void sort8(long n, long *a);
#     %rdi = n (positive multiple of 8), %rsi = a
#
# Applies the 19-comparator sorting network
#   {0,1}{2,3}{4,5}{6,7} {0,2}{1,3}{4,6}{5,7} {1,2}{5,6}
#   {0,4}{3,7}{1,5}{2,6} {1,4}{3,6} {2,4}{3,5} {3,4}
# to every consecutive group of 8 longs of a[].
#
# Vectorization (AVX2): each group is held in two registers, one 64-bit
# signed lane per element:  %ymm8 = L = v[0..3],  %ymm9 = H = v[4..7].
# Signed 64-bit compares are done with vpcmpgtq and min/max selection with
# vpblendvb / vpblendd (no AVX-512 used).  For a comparator on lanes (i,j):
#   S = vpermq copy with lanes i,j exchanged, C = R > S,
#   M = C ? S : R (=min per lane), X = C ? R : S (=max per lane),
#   result = M except lane j taken from X.  Untouched lanes survive because
#   S == R there.  Comparators on disjoint lane pairs commute, so adjacent
#   disjoint comparators of the network are fused and applied simultaneously;
#   the resulting sequence is exactly equivalent to applying NET[] in order.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  sort8
        .type   sort8, @function

sort8:
        leaq    (%rsi,%rdi,8), %rdx     # %rdx = a + 8*n (one past the end)
        movq    %rsi, %rax              # %rax = current group (v = a + g)
        cmpq    %rdx, %rax
        jae     .Ldone                  # nothing to do

.Lloop:
        vmovdqu (%rax), %ymm8           # L = v[0..3]
        vmovdqu 32(%rax), %ymm9         # H = v[4..7]

        # ---- {0,1} & {2,3}  (disjoint pairs of L, fused) ----------------
        vpermq    $0xB1, %ymm8, %ymm0   # S = L, lanes (0,1) and (2,3) exchanged
        vpcmpgtq  %ymm0, %ymm8, %ymm1  # T = L > S (signed, per lane)
        vpblendvb %ymm1, %ymm0, %ymm8, %ymm2  # M = min(L,S) per lane
        vpblendvb %ymm1, %ymm8, %ymm0, %ymm3  # X = max(L,S) per lane
        vpblendd  $0xCC, %ymm3, %ymm2, %ymm8  # L = [min01, max01, min23, max23]

        # ---- {4,5} & {6,7}  (disjoint pairs of H, fused) ----------------
        vpermq    $0xB1, %ymm9, %ymm0
        vpcmpgtq  %ymm0, %ymm9, %ymm1
        vpblendvb %ymm1, %ymm0, %ymm9, %ymm2
        vpblendvb %ymm1, %ymm9, %ymm0, %ymm3
        vpblendd  $0xCC, %ymm3, %ymm2, %ymm9

        # ---- {0,2} & {1,3}  (disjoint pairs of L, fused) ----------------
        vpermq    $0x4E, %ymm8, %ymm0   # S = L, lanes (0,2) and (1,3) exchanged
        vpcmpgtq  %ymm0, %ymm8, %ymm1
        vpblendvb %ymm1, %ymm0, %ymm8, %ymm2
        vpblendvb %ymm1, %ymm8, %ymm0, %ymm3
        vpblendd  $0xF0, %ymm3, %ymm2, %ymm8  # L = [min02, min13, max02, max13]

        # ---- {4,6} & {5,7}  (disjoint pairs of H, fused) ----------------
        vpermq    $0x4E, %ymm9, %ymm0
        vpcmpgtq  %ymm0, %ymm9, %ymm1
        vpblendvb %ymm1, %ymm0, %ymm9, %ymm2
        vpblendvb %ymm1, %ymm9, %ymm0, %ymm3
        vpblendd  $0xF0, %ymm3, %ymm2, %ymm9

        # ---- {1,2} ------------------------------------------------------
        vpermq    $0xD8, %ymm8, %ymm0   # S = L, lanes 1 and 2 exchanged
        vpcmpgtq  %ymm0, %ymm8, %ymm1
        vpblendvb %ymm1, %ymm0, %ymm8, %ymm2
        vpblendvb %ymm1, %ymm8, %ymm0, %ymm3
        vpblendd  $0x30, %ymm3, %ymm2, %ymm8  # L = [v0, min12, max12, v3]

        # ---- {5,6} ------------------------------------------------------
        vpermq    $0xD8, %ymm9, %ymm0
        vpcmpgtq  %ymm0, %ymm9, %ymm1
        vpblendvb %ymm1, %ymm0, %ymm9, %ymm2
        vpblendvb %ymm1, %ymm9, %ymm0, %ymm3
        vpblendd  $0x30, %ymm3, %ymm2, %ymm9

        # ---- {0,4} {3,7} {1,5} {2,6} (all = pairs L[i] <-> H[i], fused) --
        vmovdqa   %ymm8, %ymm0          # T = L (original)
        vpcmpgtq  %ymm9, %ymm8, %ymm1   # T = L > H (per lane)
        vpblendvb %ymm1, %ymm9, %ymm8, %ymm8  # L = min(L,H): mins of {i,i+4}
        vpblendvb %ymm1, %ymm0, %ymm9, %ymm9  # H = max(L,H): maxs of {i,i+4}

        # ---- {1,4} & {3,6}:  min -> L[1],L[3];  max -> H[0],H[2] ---------
        vpermq    $0xB1, %ymm8, %ymm0   # Vt[0] = L1, Vt[2] = L3
        vpblendd  $0x33, %ymm0, %ymm9, %ymm1  # W  = H, W[0] = L1, W[2] = L3
        vpcmpgtq  %ymm9, %ymm1, %ymm2   # CH: lane0 = (L1>H0), lane2 = (L3>H2)
        vpermq    $0xB1, %ymm2, %ymm3   # CL: lane1 = CH[0], lane3 = CH[2], rest 0
        vpermq    $0xB1, %ymm9, %ymm4   # Ut: Ut[1] = H0, Ut[3] = H2
        vpblendvb %ymm3, %ymm4, %ymm8, %ymm8  # L[1],L[3] get the minima
        vpblendvb %ymm2, %ymm0, %ymm9, %ymm9  # H[0],H[2] get the maxima

        # ---- {2,4} & {3,5}:  min -> L[2],L[3];  max -> H[0],H[1] ---------
        vpermq    $0x4E, %ymm8, %ymm0   # Vt[0] = L2, Vt[1] = L3
        vpblendd  $0x0F, %ymm0, %ymm9, %ymm1  # W  = H, W[0] = L2, W[1] = L3
        vpcmpgtq  %ymm9, %ymm1, %ymm2   # CH: lane0 = (L2>H0), lane1 = (L3>H1)
        vpermq    $0x4E, %ymm2, %ymm3   # CL: lane2 = CH[0], lane3 = CH[1], rest 0
        vpermq    $0x4E, %ymm9, %ymm4   # Ut: Ut[2] = H0, Ut[3] = H1
        vpblendvb %ymm3, %ymm4, %ymm8, %ymm8
        vpblendvb %ymm2, %ymm0, %ymm9, %ymm9

        # ---- {3,4}:  min -> L[3], max -> H[0] ----------------------------
        vpermq    $0x27, %ymm8, %ymm0   # Vt[0] = L3
        vpblendd  $0x03, %ymm0, %ymm9, %ymm1  # W  = H, W[0] = L3
        vpcmpgtq  %ymm9, %ymm1, %ymm2   # CH: lane0 = (L3>H0)
        vpermq    $0x29, %ymm2, %ymm3   # CL: lane3 = CH[0], rest 0
        vpermq    $0x27, %ymm9, %ymm4   # Ut: Ut[3] = H0
        vpblendvb %ymm3, %ymm4, %ymm8, %ymm8
        vpblendvb %ymm2, %ymm0, %ymm9, %ymm9

        vmovdqu %ymm8, (%rax)
        vmovdqu %ymm9, 32(%rax)

        addq    $64, %rax               # next group of 8 longs
        cmpq    %rdx, %rax
        jb      .Lloop

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
