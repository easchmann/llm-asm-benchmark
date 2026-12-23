# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
#
# Sorts each group of 8 consecutive 64-bit signed integers (a[8g]..a[8g+7])
# into ascending order.  n is a positive multiple of 8 (handled at runtime;
# any number of groups, including 1..3 groups, is supported).
#
# GNU assembler, AT&T syntax, System V x86-64:  n in %rdi, a in %rsi.
# Only AVX2 (256-bit) vector code, no AVX-512, no external calls.
#
# Method (4 groups processed in parallel):
#   A 4x4 transpose (vpunpcklqdq/vpunpckhqdq + vperm2i128) brings groups
#   g..g+3 into "column" form: register i holds element i of every group
#   (lane l = group l).  A bitonic sorting network is then applied using
#   per-lane 64-bit signed compare-exchanges:
#       m = vpcmpgtq(lo > hi)               ; all-ones per qword where true
#       d = (lo ^ hi) & m
#       lo = lo ^ d = min(lo,hi),  hi = hi ^ d = max(lo,hi)
#   Positions 0..3 are sorted ascending and positions 4..7 descending,
#   which makes the 8 values bitonic; a bitonic merge completes the sort
#   (half-cleaner stages: (i,i+4) (i,i+2) (i,i+1)).  Finally the columns
#   are transposed back and stored.
#
# Vector registers used: %ymm0-%ymm13 (all caller-saved).
# ---------------------------------------------------------------------------

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

# ---- ascending per-lane compare-exchange: min -> \lo, max -> \hi ----------
# m = (lo > hi) per lane (all ones); d = (lo^hi) & m; lo ^= d; hi ^= d.
.macro  CEQ lo, hi, p=ymm, m=8, d=13
        vpcmpgtq  %\p\hi, %\p\lo, %\p\m    # m = (lo > hi) ?
        vpxor     %\p\lo, %\p\hi, %\p\d    # d = lo ^ hi
        vpand     %\p\d,  %\p\m,  %\p\d    # d &= mask
        vpxor     %\p\d,  %\p\lo, %\p\lo   # lo = min(lo, hi)
        vpxor     %\p\d,  %\p\hi, %\p\hi   # hi = max(lo, hi)
.endm

# ---- descending per-lane compare-exchange: max -> \lo, min -> \hi ---------
.macro  CEQD lo, hi, p=ymm, m=8, d=13
        vpcmpgtq  %\p\lo, %\p\hi, %\p\m    # m = (hi > lo) ?
        vpxor     %\p\lo, %\p\hi, %\p\d    # d = lo ^ hi
        vpand     %\p\d,  %\p\m,  %\p\d    # d &= mask
        vpxor     %\p\d,  %\p\lo, %\p\lo   # lo = max(lo, hi)
        vpxor     %\p\d,  %\p\hi, %\p\hi   # hi = min(lo, hi)
.endm

# ---- sort 4 groups (%rdx points at their 64-byte-per-group memory) --------
.macro  SORTBATCH
        # load rows: elements 0..3 of the four consecutive groups
        vmovdqu      0(%rdx), %ymm9
        vmovdqu     64(%rdx), %ymm10
        vmovdqu    128(%rdx), %ymm11
        vmovdqu    192(%rdx), %ymm12
        # transpose 4x4 -> column form
        vpunpckhqdq %ymm10, %ymm9,  %ymm8
        vpunpcklqdq %ymm10, %ymm9,  %ymm9
        vpunpcklqdq %ymm12, %ymm11, %ymm10
        vpunpckhqdq %ymm12, %ymm11, %ymm11
        vperm2i128 $0x20, %ymm10, %ymm9,  %ymm0   # P0: element 0 per group
        vperm2i128 $0x31, %ymm10, %ymm9,  %ymm2   # P2
        vperm2i128 $0x20, %ymm11, %ymm8,  %ymm1   # P1
        vperm2i128 $0x31, %ymm11, %ymm8,  %ymm3   # P3
        # load rows: elements 4..7
        vmovdqu     32(%rdx), %ymm9
        vmovdqu     96(%rdx), %ymm10
        vmovdqu    160(%rdx), %ymm11
        vmovdqu    224(%rdx), %ymm12
        vpunpckhqdq %ymm10, %ymm9,  %ymm8
        vpunpcklqdq %ymm10, %ymm9,  %ymm9
        vpunpcklqdq %ymm12, %ymm11, %ymm10
        vpunpckhqdq %ymm12, %ymm11, %ymm11
        vperm2i128 $0x20, %ymm10, %ymm9,  %ymm4   # Q0: element 4 per group
        vperm2i128 $0x31, %ymm10, %ymm9,  %ymm6   # Q2
        vperm2i128 $0x20, %ymm11, %ymm8,  %ymm5   # Q1
        vperm2i128 $0x31, %ymm11, %ymm8,  %ymm7   # Q3

        # sort positions 0..3 ascending
        CEQ 0, 1
        CEQ 2, 3
        CEQ 0, 2
        CEQ 1, 3
        CEQ 1, 2
        # sort positions 4..7 descending  ->  8 values are bitonic
        CEQD 4, 5
        CEQD 6, 7
        CEQD 4, 6
        CEQD 5, 7
        CEQD 5, 6
        # bitonic merge (half-cleaner stages)
        CEQ 0, 4
        CEQ 1, 5
        CEQ 2, 6
        CEQ 3, 7
        CEQ 0, 2
        CEQ 1, 3
        CEQ 4, 6
        CEQ 5, 7
        CEQ 0, 1
        CEQ 2, 3
        CEQ 4, 5
        CEQ 6, 7

        # transpose positions 0..3 back to per-group rows
        vpunpckhqdq %ymm1, %ymm0,  %ymm8
        vpunpcklqdq %ymm1, %ymm0,  %ymm0
        vpunpcklqdq %ymm3, %ymm2,  %ymm10
        vpunpckhqdq %ymm3, %ymm2,  %ymm2
        vperm2i128 $0x20, %ymm10, %ymm0, %ymm9    # group g   elem 0..3
        vperm2i128 $0x31, %ymm10, %ymm0, %ymm11   # group g+2
        vperm2i128 $0x20, %ymm2,  %ymm8, %ymm10   # group g+1
        vperm2i128 $0x31, %ymm2,  %ymm8, %ymm3    # group g+3
        vmovdqu %ymm9,    0(%rdx)
        vmovdqu %ymm10,  64(%rdx)
        vmovdqu %ymm11, 128(%rdx)
        vmovdqu %ymm3,  192(%rdx)
        # transpose positions 4..7 back to per-group rows
        vpunpckhqdq %ymm5, %ymm4,  %ymm8
        vpunpcklqdq %ymm5, %ymm4,  %ymm4
        vpunpcklqdq %ymm7, %ymm6,  %ymm10
        vpunpckhqdq %ymm7, %ymm6,  %ymm6
        vperm2i128 $0x20, %ymm10, %ymm4, %ymm9    # group g   elem 4..7
        vperm2i128 $0x31, %ymm10, %ymm4, %ymm11   # group g+2
        vperm2i128 $0x20, %ymm6,  %ymm8, %ymm10   # group g+1
        vperm2i128 $0x31, %ymm6,  %ymm8, %ymm7    # group g+3
        vmovdqu %ymm9,   32(%rdx)
        vmovdqu %ymm10,  96(%rdx)
        vmovdqu %ymm11, 160(%rdx)
        vmovdqu %ymm7,  224(%rdx)
.endm

# ---- sort one group (%rdx points at its 64 bytes): used when #groups < 4 --
.macro  SORTONE
        vmovq  0(%rdx), %xmm0
        vmovq  8(%rdx), %xmm1
        vmovq 16(%rdx), %xmm2
        vmovq 24(%rdx), %xmm3
        vmovq 32(%rdx), %xmm4
        vmovq 40(%rdx), %xmm5
        vmovq 48(%rdx), %xmm6
        vmovq 56(%rdx), %xmm7
        CEQ 0, 1, xmm, 8, 9
        CEQ 2, 3, xmm, 8, 9
        CEQ 0, 2, xmm, 8, 9
        CEQ 1, 3, xmm, 8, 9
        CEQ 1, 2, xmm, 8, 9
        CEQD 4, 5, xmm, 8, 9
        CEQD 6, 7, xmm, 8, 9
        CEQD 4, 6, xmm, 8, 9
        CEQD 5, 7, xmm, 8, 9
        CEQD 5, 6, xmm, 8, 9
        CEQ 0, 4, xmm, 8, 9
        CEQ 1, 5, xmm, 8, 9
        CEQ 2, 6, xmm, 8, 9
        CEQ 3, 7, xmm, 8, 9
        CEQ 0, 2, xmm, 8, 9
        CEQ 1, 3, xmm, 8, 9
        CEQ 4, 6, xmm, 8, 9
        CEQ 5, 7, xmm, 8, 9
        CEQ 0, 1, xmm, 8, 9
        CEQ 2, 3, xmm, 8, 9
        CEQ 4, 5, xmm, 8, 9
        CEQ 6, 7, xmm, 8, 9
        vmovq %xmm0,  0(%rdx)
        vmovq %xmm1,  8(%rdx)
        vmovq %xmm2, 16(%rdx)
        vmovq %xmm3, 24(%rdx)
        vmovq %xmm4, 32(%rdx)
        vmovq %xmm5, 40(%rdx)
        vmovq %xmm6, 48(%rdx)
        vmovq %xmm7, 56(%rdx)
.endm

# ---------------------------------------------------------------------------
# void sort8(long n, long *a)
# ---------------------------------------------------------------------------
sort8:
        lea     (%rsi, %rdi, 8), %r11   # one-past-end byte address of a
        mov     %rdi, %rax
        shr     $3, %rax                # G = n / 8  (number of groups)
        mov     %rax, %r8
        and     $3, %r8d                # r8 = G % 4
        shr     $2, %rax                # B = G / 4  (full 4-group batches)
        test    %rax, %rax
        je      .Lsmall

        mov     %rsi, %rdx              # rdx = batch pointer (groups 4k..4k+3)
.Lbatch:
        SORTBATCH
        add     $256, %rdx
        dec     %rax
        jne     .Lbatch

        test    %r8d, %r8d              # leftover groups (G % 4)?
        je      .Ldone
        # yes: re-sort the last 4 groups with an aligned batch — this covers
        # the G%4 unprocessed groups at the end (re-sorting groups that are
        # already sorted is harmless).
        lea     -256(%r11), %rdx
        SORTBATCH
.Ldone:
        vzeroupper
        ret

.Lsmall:                                # G in {1,2,3}: one group at a time
        mov     %r8, %rax               # loop count = number of groups
        mov     %rsi, %rdx
.Lone:
        SORTONE
        add     $64, %rdx
        dec     %rax
        jne     .Lone
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
