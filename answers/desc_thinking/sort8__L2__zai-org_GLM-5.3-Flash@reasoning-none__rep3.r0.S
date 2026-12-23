# ---------------------------------------------------------------------------
#  sort8.S - void sort8(long n, long *a)
#
#  Sorts every group of 8 consecutive longs (int64_t) of `a` in place:
#    for each 0 <= g < n/8 :  a[8g] <= a[8g+1] <= ... <= a[8g+7]
#  n is a positive multiple of 8, a is input and output.
#
#  GNU as / AT&T syntax, System V AMD64 (n in %rdi, a in %rsi).
#  Uses AVX2 only (no AVX-512), calls no functions.
#
#  Method:
#    Four consecutive groups are sorted at once in "element-major" layout:
#    register %ymm{k}, lane g holds element k of group g.  Every lane is an
#    independent copy of the same 8-element problem, so a fixed 19-comparator
#    sorting network (Batcher's odd-even mergesort) with lane-parallel
#    compare-exchanges sorts all four groups simultaneously.  A compare-
#    exchange is one signed 64-bit compare (AVX2 VPCMPGTQ) plus two
#    data-dependent blends (VBLENDVPD): min -> lower slot, max -> upper slot.
#
#    The transposing gather/scatter between memory (group-major) and the
#    element-major network layout is built from 256-bit block loads/stores,
#    64-bit unpcks (vpunpcklqdq/vpunpckhqdq) and 128-bit-half permutes
#    (vperm2i128).  Comment notation: gGeK = element K of group G.
#
#    Remainder: blocks of 4 groups are processed while >= 4 groups remain.
#    If 1..3 groups remain, the final 4-group block (bytes [end-256, end))
#    is processed once more; groups already sorted are unchanged by the
#    network, so this sorts exactly the missing groups.  If n < 32, every
#    group is broadcast into all four lanes of the very same network and
#    only the two low 256-bit results are written back.
# ---------------------------------------------------------------------------

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4

# --- compare-exchange: per lane, I = min(I,J), J = max(I,J) -----------------
# %ymm8 = compare mask, %ymm9 = saved copy of I.
.macro  CEQ I, J
    vpcmpgtq   \J, \I, %ymm8          # mask lane = (I > J), signed
    vmovdqa    %ymm9, \I              # remember original I
    vblendvpd  %ymm8, \J, \I, \I      # I = mask ? J : I          -> min
    vblendvpd  %ymm8, %ymm9, \J, \J   # J = mask ? save(I) : J    -> max
.endm

# --- Batcher's odd-even mergesort: 8 element-major slots, 19 CEs ------------
.macro  SORTNET8
    CEQ %ymm0, %ymm1
    CEQ %ymm2, %ymm3
    CEQ %ymm0, %ymm2
    CEQ %ymm1, %ymm3
    CEQ %ymm1, %ymm2                  # slots 0..3 sorted
    CEQ %ymm4, %ymm5
    CEQ %ymm6, %ymm7
    CEQ %ymm4, %ymm6
    CEQ %ymm5, %ymm7
    CEQ %ymm5, %ymm6                  # slots 4..7 sorted
    CEQ %ymm0, %ymm4                  # ---- merge of the two sorted halves
    CEQ %ymm2, %ymm6                  # ---- (even-indexed submerge)
    CEQ %ymm2, %ymm4
    CEQ %ymm1, %ymm5                  # ---- (odd-indexed submerge)
    CEQ %ymm3, %ymm7
    CEQ %ymm3, %ymm5
    CEQ %ymm1, %ymm2                  # ---- cross-over comparisons
    CEQ %ymm3, %ymm4
    CEQ %ymm5, %ymm6
.endm

# --- load the four groups at \P into element-major slots %ymm0..%ymm7 -------
.macro  IN4 P
    vmovdqu      0(\P), %ymm10        # g0e0 g0e1 g0e2 g0e3
    vmovdqu     64(\P), %ymm11        # g1e0 g1e1 g1e2 g1e3
    vmovdqu    128(\P), %ymm12        # g2e0 g2e1 g2e2 g2e3
    vmovdqu    192(\P), %ymm13        # g3e0 g3e1 g3e2 g3e3
    vpunpcklqdq %ymm11, %ymm10, %ymm14   # g0e0 g1e0 g0e2 g1e2
    vpunpckhqdq %ymm11, %ymm10, %ymm15   # g0e1 g1e1 g0e3 g1e3
    vpunpcklqdq %ymm13, %ymm12, %ymm10   # g2e0 g3e0 g2e2 g3e2
    vpunpckhqdq %ymm13, %ymm12, %ymm11   # g2e1 g3e1 g2e3 g3e3
    vperm2i128 $0x20, %ymm10, %ymm14, %ymm0   # E0: g0e0 g1e0 g2e0 g3e0
    vperm2i128 $0x31, %ymm10, %ymm14, %ymm2   # E2: g0e2 g1e2 g2e2 g3e2
    vperm2i128 $0x20, %ymm11, %ymm15, %ymm1   # E1: g0e1 g1e1 g2e1 g3e1
    vperm2i128 $0x31, %ymm11, %ymm15, %ymm3   # E3: g0e3 g1e3 g2e3 g3e3
    vmovdqu     32(\P), %ymm10        # g0e4 g0e5 g0e6 g0e7
    vmovdqu     96(\P), %ymm11        # g1e4 g1e5 g1e6 g1e7
    vmovdqu    160(\P), %ymm12        # g2e4 g2e5 g2e6 g2e7
    vmovdqu    224(\P), %ymm13        # g3e4 g3e5 g3e6 g3e7
    vpunpcklqdq %ymm11, %ymm10, %ymm14   # g0e4 g1e4 g0e6 g1e6
    vpunpckhqdq %ymm11, %ymm10, %ymm15   # g0e5 g1e5 g0e7 g1e7
    vpunpcklqdq %ymm13, %ymm12, %ymm10   # g2e4 g3e4 g2e6 g3e6
    vpunpckhqdq %ymm13, %ymm12, %ymm11   # g2e5 g3e5 g2e7 g3e7
    vperm2i128 $0x20, %ymm10, %ymm14, %ymm4   # E4: g0e4 g1e4 g2e4 g3e4
    vperm2i128 $0x31, %ymm10, %ymm14, %ymm6   # E6: g0e6 g1e6 g2e6 g3e6
    vperm2i128 $0x20, %ymm11, %ymm15, %ymm5   # E5: g0e5 g1e5 g2e5 g3e5
    vperm2i128 $0x31, %ymm11, %ymm15, %ymm7   # E7: g0e7 g1e7 g2e7 g3e7
.endm

# --- store element-major slots %ymm0..%ymm7 back into the four groups ------
.macro  OUT4 P
    vpunpcklqdq %ymm1, %ymm0, %ymm10   # g0e0 g0e1 g2e0 g2e1
    vpunpcklqdq %ymm3, %ymm2, %ymm11   # g0e2 g0e3 g2e2 g2e3
    vpunpckhqdq %ymm1, %ymm0, %ymm12   # g1e0 g1e1 g3e0 g3e1
    vpunpckhqdq %ymm3, %ymm2, %ymm13   # g1e2 g1e3 g3e2 g3e3
    vperm2i128 $0x20, %ymm11, %ymm10, %ymm14  # g0e0 g0e1 g0e2 g0e3
    vmovdqu      %ymm14, 0(\P)
    vperm2i128 $0x31, %ymm11, %ymm10, %ymm14  # g2e0 g2e1 g2e2 g2e3
    vmovdqu      %ymm14, 128(\P)
    vperm2i128 $0x20, %ymm13, %ymm12, %ymm14  # g1e0 g1e1 g1e2 g1e3
    vmovdqu      %ymm14, 64(\P)
    vperm2i128 $0x31, %ymm13, %ymm12, %ymm14  # g3e0 g3e1 g3e2 g3e3
    vmovdqu      %ymm14, 192(\P)
    vpunpcklqdq %ymm5, %ymm4, %ymm10   # g0e4 g0e5 g2e4 g2e5
    vpunpcklqdq %ymm7, %ymm6, %ymm11   # g0e6 g0e7 g2e6 g2e7
    vpunpckhqdq %ymm5, %ymm4, %ymm12   # g1e4 g1e5 g3e4 g3e5
    vpunpckhqdq %ymm7, %ymm6, %ymm13   # g1e6 g1e7 g3e6 g3e7
    vperm2i128 $0x20, %ymm11, %ymm10, %ymm14  # g0e4 g0e5 g0e6 g0e7
    vmovdqu      %ymm14, 32(\P)
    vperm2i128 $0x31, %ymm11, %ymm10, %ymm14  # g2e4 g2e5 g2e6 g2e7
    vmovdqu      %ymm14, 160(\P)
    vperm2i128 $0x20, %ymm13, %ymm12, %ymm14  # g1e4 g1e5 g1e6 g1e7
    vmovdqu      %ymm14, 96(\P)
    vperm2i128 $0x31, %ymm13, %ymm12, %ymm14  # g3e4 g3e5 g3e6 g3e7
    vmovdqu      %ymm14, 224(\P)
.endm

# --- load one group (\P) broadcast into all four lanes of the slots --------
.macro  IN1 P
    vpbroadcastq  0(\P), %ymm0
    vpbroadcastq  8(\P), %ymm1
    vpbroadcastq 16(\P), %ymm2
    vpbroadcastq 24(\P), %ymm3
    vpbroadcastq 32(\P), %ymm4
    vpbroadcastq 40(\P), %ymm5
    vpbroadcastq 48(\P), %ymm6
    vpbroadcastq 56(\P), %ymm7
.endm

# --- store the (lane-equal) results back into the one group at \P ----------
.macro  OUT1 P
    vpunpcklqdq %ymm1, %ymm0, %ymm10   # g0e0 g0e1 g0e0 g0e1
    vpunpcklqdq %ymm3, %ymm2, %ymm11   # g0e2 g0e3 g0e2 g0e3
    vperm2i128 $0x20, %ymm11, %ymm10, %ymm12
    vmovdqu      %ymm12, 0(\P)         # elements 0..3
    vpunpcklqdq %ymm5, %ymm4, %ymm10
    vpunpcklqdq %ymm7, %ymm6, %ymm11
    vperm2i128 $0x20, %ymm11, %ymm10, %ymm12
    vmovdqu      %ymm12, 32(\P)        # elements 4..7
.endm

# ---------------------------------------------------------------------------
    .p2align 4
sort8:
    lea     (%rsi,%rdi,8), %r11        # r11 = one-past-the-end (bytes)
    mov     %rsi, %r10                 # r10 = current block pointer
    mov     %rdi, %rax
    shr     $5, %rax                   # rax = n/32 : full 4-group blocks
    test    %rax, %rax
    jz      .Lfew
.Lloop:
    IN4 %r10
    SORTNET8
    OUT4 %r10
    add     $256, %r10
    dec     %rax
    jne     .Lloop
    test    $31, %rdi                  # leftover 1..3 groups?
    je      .Ldone
    lea     -256(%r11), %r10           # re-run the final 4-group block
    IN4 %r10                        # (sorted groups sort to themselves,
    SORTNET8                      #  so this covers exactly the leftovers)
    OUT4 %r10
.Ldone:
    vzeroupper
    ret

.Lfew:                             # n < 32 : one to three groups only
    mov     %rdi, %rax
    shr     $3, %rax                   # rax = number of groups
.Lsloop:
    IN1 %r10
    SORTNET8
    OUT1 %r10
    add     $64, %r10
    dec     %rax
    jne     .Lsloop
    vzeroupper
    ret

    .size   sort8, . - sort8
