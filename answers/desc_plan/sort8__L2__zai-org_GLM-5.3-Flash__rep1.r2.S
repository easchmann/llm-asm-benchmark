/*
    sort8(long n, long *a)

    Sorts every consecutive group of 8 signed 64-bit integers in ascending
    order, in place.  n is guaranteed to be a positive multiple of 8.

    Strategy:
      - One group of 8 qwords is exactly 64 bytes = two 256-bit vectors.
        ymm0 holds elements 0..3, ymm1 holds elements 4..7 of a group.
      - A 6-stage bitonic sorting network (24 comparators, 4 in parallel
        per stage) is applied, fully unrolled and branchless.
      - Since AVX2 has no signed 64-bit min/max, a per-qword "greater than"
        mask is synthesized from 32-bit compares via the lexicographic
        identity:
            a >s b  <=>  hi(a) >s hi(b)
                       OR (hi(a) == hi(b) AND lo(a) >u lo(b))
        where the unsigned comparison of low dwords is obtained by
        flipping the sign bit of every dword and using vpcmpgtd:
            (x^2^31) >s (y^2^31)  <=>  x >u y
      - Bitonic stages that stay inside one vector are implemented with a
        vpermq "partner" permutation, one mask, and a vpblendd selection.

    ABI: rdi = n, rsi = a.  No stack frame, no calls, only caller-saved
    registers.  AVX2 only (no AVX-512, no legacy SSE).
*/

    .text
    .globl  sort8
    .type   sort8, @function

/*
    GT64 dst, a, b:
    Every dword of dst that belongs to qword lane i becomes all-ones iff
    (qword i of a) > (qword i of b) as signed 64-bit, else all dwords of
    that qword become zero.  (Verdict duplicated across both dwords.)
    Requires ymm15 == 0x80000000 broadcast.  Clobbers ymm3..ymm6.
    dst must not be ymm3..ymm6; a,b must not be ymm3..ymm6/dst.
*/
.macro GT64 dst, a, b
    vpshufd  $0xF5, \a, %ymm3        /* Ah = high dwords duplicated          */
    vpshufd  $0xF5, \b, %ymm4        /* Bh                                   */
    vpcmpgtd %ymm4, %ymm3, \dst      /* Hgt = (Ah >s Bh) per dword pair      */
    vpcmpeqd %ymm4, %ymm3, %ymm3     /* Heq                                  */
    vpxor    %ymm15, \a, %ymm5       /* flip sign bits of all dwords of a    */
    vpshufd  $0xA0, %ymm5, %ymm6     /* Al = low dwords duplicated           */
    vpxor    %ymm15, \b, %ymm5       /* flip sign bits of all dwords of b    */
    vpshufd  $0xA0, %ymm5, %ymm5     /* Bl                                   */
    vpcmpgtd %ymm5, %ymm6, %ymm6     /* Lgt = (Al >s Bl) == (a_lo >u b_lo)   */
    vpand    %ymm6, %ymm3, %ymm3     /* Heq & Lgt                            */
    vpor     %ymm3, \dst, \dst       /* G  = Hgt | (Heq & Lgt)               */
.endm

/*
    CEINTRA src, vpq, bl:
    Intra-vector compare-exchange on qword pairs.  vpq builds the partner
    pattern (0xB1 -> pairs (0,1)/(2,3); 0x4E -> pairs (0,2)/(1,3)), a full
    signed 64-bit compare against the mirrored lanes is produced by GT64,
    and vpblendd with bl places min ("m") or max ("M") into each qword
    lane as the stage requires.
    G = (src > P).  Therefore:
        min = (~G & src) | (G & P)
        max = ( G & src) | (~G & P)
    In AT&T syntax `vpandn s2, s1, d` computes d = (~s1) & s2, so the
    MASK must be the middle operand to negate it.
    Blend: `vpblendd $imm, s2, s1, d` -> d = (bit set) ? s2 : s1,
    so ymm4 (maxP) is taken where the imm bit is set, ymm3 (minP) where
    clear.  Each qword lane controls its two dword bits.
    Clobbers ymm2..ymm7.
*/
.macro CEINTRA src, vpq, bl
    vpermq   $\vpq, \src, %ymm2      /* P = partner of each qword lane       */
    GT64     %ymm7, \src, %ymm2      /* G = (src > P) per qword              */
    vpandn   \src, %ymm7, %ymm3      /* ~G & src                             */
    vpand    %ymm2, %ymm7, %ymm4     /* G & P                                */
    vpor     %ymm4, %ymm3, %ymm3     /* minP (same value in both pair lanes) */
    vpandn   %ymm2, %ymm7, %ymm4     /* ~G & P                               */
    vpand    \src, %ymm7, %ymm5      /* G & src                              */
    vpor     %ymm5, %ymm4, %ymm4     /* maxP (same value in both pair lanes) */
    vpblendd $\bl, %ymm4, %ymm3, \src /* per qword: bit set -> maxP else minP */
.endm

    .p2align 5
sort8:
    /* Build the 0x80000000 broadcast constant in ymm15 (no data refs). */
    vpcmpeqd %ymm15, %ymm15, %ymm15  /* all ones                             */
    vpsrld   $1, %ymm15, %ymm15      /* 0x7FFFFFFF                           */
    vpslld   $31, %ymm15, %ymm15     /* 0x80000000                           */

.Lloop:
    vmovdqu   (%rsi), %ymm0          /* elements 8g+0 .. 8g+3                */
    vmovdqu  32(%rsi), %ymm1         /* elements 8g+4 .. 8g+7                */

    /* ---- Stage 1: (0,1)up (2,3)down | (4,5)up (6,7)down ----
       reflection pairing; both vectors select (m,M,M,m)                 */
    CEINTRA  %ymm0, 0xB1, 0x3C
    CEINTRA  %ymm1, 0xB1, 0x3C

    /* ---- Stage 2: (0,2)up (1,3)up | (4,6)down (5,7)down ----
       half-swap pairing;  Y0 select (m,m,M,M), Y1 select (M,M,m,m)      */
    CEINTRA  %ymm0, 0x4E, 0xF0
    CEINTRA  %ymm1, 0x4E, 0x0F

    /* ---- Stage 3: (0,1)up (2,3)up | (4,5)down (6,7)down ----
       reflection pairing; Y0 -> (m,M,m,M), Y1 -> (M,m,M,m)              */
    CEINTRA  %ymm0, 0xB1, 0xCC
    CEINTRA  %ymm1, 0xB1, 0x33
    /* After stages 1-3: ymm0 ascending, ymm1 descending (bitonic halves). */

    /* ---- Stage 4: (0,4)up (1,5)up (2,6)up (3,7)up ----
       cross-register: all four comparators share one mask; min -> ymm0,
       max -> ymm1 (standard bitonic half-cleaner).
       G = (Y0 > Y1):  min = (~G & Y0) | (G & Y1),
                       max = ( G & Y0) | (~G & Y1).                      */
    GT64     %ymm7, %ymm0, %ymm1
    vpandn   %ymm0, %ymm7, %ymm2     /* ~G & Y0                              */
    vpand    %ymm1, %ymm7, %ymm3     /* G & Y1                               */
    vpor     %ymm3, %ymm2, %ymm2     /* min per lane                         */
    vpandn   %ymm1, %ymm7, %ymm3     /* ~G & Y1                              */
    vpand    %ymm0, %ymm7, %ymm4     /* G & Y0                               */
    vpor     %ymm4, %ymm3, %ymm4     /* max per lane                         */
    vmovdqa  %ymm2, %ymm0
    vmovdqa  %ymm4, %ymm1

    /* ---- Stage 5: (0,2)up (1,3)up | (4,6)up (5,7)up ----
       half-swap pairing, both select (m,m,M,M)                          */
    CEINTRA  %ymm0, 0x4E, 0xF0
    CEINTRA  %ymm1, 0x4E, 0xF0

    /* ---- Stage 6: (0,1)up (2,3)up | (4,5)up (6,7)up ----
       reflection pairing, both select (m,M,m,M).  Group fully sorted.   */
    CEINTRA  %ymm0, 0xB1, 0xCC
    CEINTRA  %ymm1, 0xB1, 0xCC

    vmovdqu  %ymm0, (%rsi)
    vmovdqu  %ymm1, 32(%rsi)
    addq     $64, %rsi               /* next group                           */
    subq     $8, %rdi                /* consume 8 elements                   */
    jne      .Lloop

    vzeroupper
    ret

    .size sort8, .-sort8
