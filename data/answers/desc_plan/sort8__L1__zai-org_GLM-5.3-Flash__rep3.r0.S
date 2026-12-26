# ---------------------------------------------------------------------------
# sort8(long n, long *a)  --  System V x86-64, GNU as, AT&T syntax
#
# Sorts each group of 8 consecutive longs (64 bytes = two full ymm
# registers) into ascending order, in place.  Pure AVX2 bitonic sorting
# network: one fixed, branch-free instruction stream per group, executed
# once per loop iteration; the only data dependence is the trip count n/8.
#
# Registers on entry: rdi = n, rsi = a.
# Working registers inside loop:
#   ymm0 = L : groups elements 0..3
#   ymm1 = H : group elements 4..7
#   ymm2    : vpcmpgtq mask   (scratch)
#   ymm3    : permuted partner image (scratch)
#   ymm4    : pairwise-min vector     (scratch)
# No callee-saved register is touched; no stack frame is used.
# ---------------------------------------------------------------------------

    .text
    .globl  sort8
    .type   sort8, @function

# ---- CE_ADJ reg, imm ------------------------------------------------------
# Compare-exchange the two disjoint adjacent qword pairs of reg
# (lanes [x0 x1 x2 x3]): pairs (x0,x1) and (x2,x3).
# imm = VPBLENDD direction constant (bit set -> take MAX component):
#   0xCC asc/asc, 0x3C asc/desc, 0xC3 desc/asc, 0x33 desc/desc.
.macro  CE_ADJ  reg, imm
    vpshufd   $0x4e, \reg, %ymm3           # ymm3 = [x1 x0 x3 x2]  (partners)
    vpcmpgtq  %ymm3, \reg, %ymm2           # ymm2 = (reg > partner) per qword
    vpblendvb %ymm2, %ymm3, \reg, %ymm4    # ymm4 = pairwise minima
    vpblendvb %ymm2, \reg, %ymm3, \reg     # reg  = pairwise maxima
    vpblendd  $\imm, \reg, %ymm4, \reg     # place min/max per direction bits
.endm

# ---- CE_STR reg, imm ------------------------------------------------------
# Compare-exchange the two disjoint stride-2 qword pairs of reg:
# pairs (x0,x2) and (x1,x3).
#   0xF0 asc/asc, 0x0F desc/desc.
.macro  CE_STR  reg, imm
    vpermq    $0x4e, \reg, %ymm3           # ymm3 = [x2 x3 x0 x1]  (partners)
    vpcmpgtq  %ymm3, \reg, %ymm2
    vpblendvb %ymm2, %ymm3, \reg, %ymm4    # ymm4 = pairwise minima
    vpblendvb %ymm2, \reg, %ymm3, \reg     # reg  = pairwise maxima
    vpblendd  $\imm, \reg, %ymm4, \reg
.endm

    .p2align 4
sort8:
    # rdi = n (elements, positive multiple of 8), rsi = a
    lea     (%rsi, %rdi, 8), %rdx          # rdx = a + 8*n = byte end pointer

.Lloop:
    cmp     %rdx, %rsi                     # while (rsi < end)
    jae     .Ldone

    vmovupd (%rsi), %ymm0                  # L = a[8g .. 8g+3]
    vmovupd 32(%rsi), %ymm1                # H = a[8g+4 .. 8g+7]

    # --- build two bitonic 4-sequences and sort halves in opposite ways ---
    CE_ADJ  %ymm0, 0x3c                    # L: (0,1)asc  (2,3)desc
    CE_ADJ  %ymm1, 0xc3                    # H: (4,5)desc (6,7)asc
    CE_STR  %ymm0, 0xf0                    # L: (0,2)asc  (1,3)asc
    CE_STR  %ymm1, 0x0f                    # H: (4,6)desc (5,7)desc
    CE_ADJ  %ymm0, 0xcc                    # L fully sorted ascending
    CE_ADJ  %ymm1, 0x33                    # H fully sorted descending

    # --- cross merge: pairs (i, i+4), min -> L, max -> H -------------------
    vpcmpgtq  %ymm1, %ymm0, %ymm2          # mask = (L > H) per qword
    vpblendvb %ymm2, %ymm0, %ymm1, %ymm3   # ymm3 = max(L,H)  (tmp)
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0   # L    = min(L,H)
    vmovdqa   %ymm3, %ymm1                 # H    = max vectors

    # --- final bitonic merges of both halves (ascending) -------------------
    CE_STR  %ymm0, 0xf0                    # L: (0,2)asc (1,3)asc
    CE_STR  %ymm1, 0xf0                    # H: (4,6)asc (5,7)asc
    CE_ADJ  %ymm0, 0xcc                    # L: (0,1)asc (2,3)asc
    CE_ADJ  %ymm1, 0xcc                    # H: (4,5)asc (6,7)asc

    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, 32(%rsi)
    add     $64, %rsi                      # next group
    jmp     .Lloop

.Ldone:
    vzeroupper
    ret

    .size   sort8, .-sort8
