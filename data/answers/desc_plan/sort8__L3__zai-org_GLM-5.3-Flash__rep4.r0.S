/*  sort8.S -- Sort each consecutive group of 8 longs of a[] into ascending order.
 *
 *  void sort8(long n, long *a)
 *  GNU assembler (AT&T syntax), x86-64 Linux, System V ABI.
 *  AVX2 only (no AVX-512), no calls, no stack frame.
 *
 *  Register usage:
 *    RDI : n (consumed at entry)
 *    RSI : moving group cursor (byte address of current group)
 *    RAX : one-past-the-end address  a + 8*n
 *    YMM0: group elements 0..3 (qword lane i = element i)
 *    YMM1: group elements 4..7 (qword lane i = element i+4)
 *    YMM2: permuted "partner" vector
 *    YMM3: compare mask from vpcmpgtq (all-ones / all-zero per qword lane)
 *    YMM4: min vector (S)   YMM5: max vector (L)
 *
 *  Every compare-exchange keeps each element at its original lane index,
 *  so A always holds elements 0..3 and B always holds elements 4..7;
 *  storing the two registers back is sufficient.
 *
 *  Bitonic network (asc = smaller value to lower lane index):
 *    S1: (0,1)asc (2,3)desc | (4,5)desc (6,7)asc     (stride 1, in-register)
 *    S2: (0,2)asc (1,3)asc  | (4,6)desc (5,7)desc    (stride 2, in-register)
 *    S3: (0,1)asc (2,3)asc  | (4,5)desc (6,7)desc    (stride 1, in-register)
 *    S4: (0,4) (1,5) (2,6) (3,7) all asc             (cross-register)
 *    S5: (0,2)asc (1,3)asc  | (4,6)asc (5,7)asc      (stride 2, in-register)
 *    S6: (0,1)asc (2,3)asc  | (4,5)asc (6,7)asc      (stride 1, in-register)
 *
 *  Per compare-exchange: partner = permute, mask = vpcmpgtq(X, partner),
 *  S = vpblendvb(mask ? partner : X) = min, L = vpblendvb(mask ? X : partner)
 *  = max, then one vpblendd with a direction immediate re-selects min/max
 *  at the correct lane positions.
 *
 *  vpblendd immediate reference (dword granularity; qword lane i owns dwords
 *  2i and 2i+1; bit set -> take dword from L, clear -> from S):
 *    asc,  stride 1 (pairs (0,1),(2,3)): L at lanes 1,3 -> 0xCC
 *    desc, stride 1                    : L at lanes 0,2 -> 0x33
 *    asc,  stride 2 (pairs (0,2),(1,3)): L at lanes 2,3 -> 0xC0
 *    desc, stride 2                    : L at lanes 0,1 -> 0x0F
 *    S1 in A: lane0=S lane1=L lane2=L lane3=S          -> 0x3C
 *    S1 in B: lane0=L lane1=S lane2=S lane3=L          -> 0xC3
 */

    .text
    .globl  sort8
    .type   sort8, @function
sort8:
    /* rdi = n, rsi = a.  rax = a + 8*n : one-past-the-end byte address. */
    leaq    (%rsi,%rdi,8), %rax
    jmp     .Ltest

    .p2align 5
.Lloop:
    /* Load one group: elements 0..3 -> ymm0, elements 4..7 -> ymm1. */
    vmovdqu         (%rsi), %ymm0
    vmovdqu         32(%rsi), %ymm1

    /* ---- Stage 1 ---- */
    /* A: (0,1) asc, (2,3) desc.  Partner = swap adjacent qwords. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpcmpgtq        %ymm2, %ymm0, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4      /* S = min */
    vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5      /* L = max */
    vpblendd        $0x3C, %ymm5, %ymm4, %ymm0
    /* B: (4,5) desc, (6,7) asc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpcmpgtq        %ymm2, %ymm1, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb       %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd        $0xC3, %ymm5, %ymm4, %ymm1

    /* ---- Stage 2 ---- */
    /* A: (0,2) asc, (1,3) asc.  Partner = swap 128-bit halves. */
    vperm2i128      $0x01, %ymm0, %ymm0, %ymm2
    vpcmpgtq        %ymm2, %ymm0, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd        $0xC0, %ymm5, %ymm4, %ymm0
    /* B: (4,6) desc, (5,7) desc. */
    vperm2i128      $0x01, %ymm1, %ymm1, %ymm2
    vpcmpgtq        %ymm2, %ymm1, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb       %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd        $0x0F, %ymm5, %ymm4, %ymm1

    /* ---- Stage 3 ---- */
    /* A: (0,1) asc, (2,3) asc. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpcmpgtq        %ymm2, %ymm0, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd        $0xCC, %ymm5, %ymm4, %ymm0
    /* B: (4,5) desc, (6,7) desc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpcmpgtq        %ymm2, %ymm1, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb       %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd        $0x33, %ymm5, %ymm4, %ymm1

    /* ---- Stage 4: cross-register, lane i of A pairs with lane i of B ---- */
    vpcmpgtq        %ymm1, %ymm0, %ymm3             /* mask = A > B */
    vmovdqa         %ymm0, %ymm2                    /* save old A */
    vpblendvb       %ymm3, %ymm1, %ymm0, %ymm0      /* A = min(A,B) */
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm1      /* B = max(A,B) */

    /* ---- Stage 5 ---- */
    /* A: (0,2) asc, (1,3) asc. */
    vperm2i128      $0x01, %ymm0, %ymm0, %ymm2
    vpcmpgtq        %ymm2, %ymm0, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd        $0xC0, %ymm5, %ymm4, %ymm0
    /* B: (4,6) asc, (5,7) asc. */
    vperm2i128      $0x01, %ymm1, %ymm1, %ymm2
    vpcmpgtq        %ymm2, %ymm1, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb       %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd        $0xC0, %ymm5, %ymm4, %ymm1

    /* ---- Stage 6 ---- */
    /* A: (0,1) asc, (2,3) asc. */
    vpshufd         $0xB1, %ymm0, %ymm2
    vpcmpgtq        %ymm2, %ymm0, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb       %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd        $0xCC, %ymm5, %ymm4, %ymm0
    /* B: (4,5) asc, (6,7) asc. */
    vpshufd         $0xB1, %ymm1, %ymm2
    vpcmpgtq        %ymm2, %ymm1, %ymm3
    vpblendvb       %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb       %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd        $0xCC, %ymm5, %ymm4, %ymm1

    /* Store group back and advance to the next group. */
    vmovdqu         %ymm0, (%rsi)
    vmovdqu         %ymm1, 32(%rsi)
    addq            $64, %rsi

.Ltest:
    cmpq            %rax, %rsi
    jb              .Lloop                          /* while rsi < end */

    vzeroupper
    ret
    .size   sort8, .-sort8
