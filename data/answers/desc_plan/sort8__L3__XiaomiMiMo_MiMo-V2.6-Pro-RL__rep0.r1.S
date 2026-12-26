/* ===========================================================================
 *  void sort8(long n, long *a)
 *
 *  n is a positive multiple of 8, a[] holds n 64-bit signed longs.  Every
 *  consecutive group of eight elements is sorted ascending, in place.  The
 *  groups are independent, so the routine is one loop over the groups.
 *
 *  System V AMD64 : n in %rdi, a in %rsi.  Only caller-saved registers are
 *  used (%rdi, %rsi and the volatile %ymm registers); the stack is untouched
 *  and no function is called.  AVX2 is required (vpermq / vpcmpgtq /
 *  vpblendd / vpblendvb); no AVX-512 instruction is used.
 *
 *  Layout of one 8 element group in the vector registers:
 *
 *        %ymm0 : a[0] a[1] a[2] a[3]     (qword lanes 0..3)
 *        %ymm1 : a[4] a[5] a[6] a[7]     (qword lanes 0..3)
 *
 *  Batcher's odd-even mergesort network for 8 inputs (19 comparators).
 *  Every comparator is directed: the smaller value ends up at the lower index.
 *
 *        sort low   four : (0,1)(2,3)(0,2)(1,3)(1,2)
 *        sort high  four : (4,5)(6,7)(4,6)(5,7)(5,6)
 *        merge stage A   : (0,4)(1,5)(2,6)(3,7)   one 4-lane aligned cmpx
 *        merge stage B   : (2,4)(3,5)
 *        merge stage C   : (1,2)(3,4)(5,6)
 *
 *  NOTE on the single-lane blends (plan section 5):
 *  There is no "vpblendq" with an immediate in x86-64; the immediate blend
 *  select is dword granular (VEX.NDS.256.66.0F3A.W0 0E /r ib -> vpblendd).
 *  To copy a single qword lane L we therefore select both of its dwords:
 *  the mask bit is 3 << (2*L), i.e. lanes 0..3 -> 0x03, 0x0c, 0x30, 0xc0.
 *  (AT&T operands are reversed w.r.t. Intel syntax: the immediate selects
 *  elements from the *first* listed register, as in vpblendvb below.)
 * =========================================================================== */

/* ------------------------------------------------------------------------
 * INTRA Y, IMM, FLIP
 *   compare-exchange of the qword lanes p and q (p < q) of register Y.
 *   IMM is the vpermq immediate that swaps lanes p and q, FLIP is a register
 *   holding 0x80 in every byte of qword lane q and 0 elsewhere.
 *   min -> lane p, max -> lane q, every other lane is untouched.
 *   %ymm2, %ymm3 are scratch.   (4 instructions)
 * -------------------------------------------------------------------- */
        .macro  INTRA Y, IMM, FLIP
        vpermq    $\IMM, %\Y, %ymm2
        vpcmpgtq  %ymm2, %\Y, %ymm3
        vpxor     %\FLIP, %ymm3, %ymm3
        vpblendvb %ymm3, %ymm2, %\Y, %\Y
        .endm

/* ------------------------------------------------------------------------
 * CX_ALIGN
 *   lane aligned compare-exchange of %ymm0 against %ymm1:  min -> %ymm0,
 *   max -> %ymm1, for all four lanes at once (the four comparators
 *   (0,4)(1,5)(2,6)(3,7)).  A temporary is needed because ymm0 is the first
 *   operand of the max blend and must still be intact when it is taken.
 *   %ymm3, %ymm4 are scratch.   (4 instructions)
 * -------------------------------------------------------------------- */
        .macro  CX_ALIGN
        vpcmpgtq  %ymm1, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1
        vmovdqa   %ymm4, %ymm0
        .endm

/* ------------------------------------------------------------------------
 * CX_MIS IMM, MASKA, MASKB
 *   compare-exchange of %ymm0 lane p with %ymm1 lane q (p != q).
 *   IMM    : the vpermq immediate that swaps lanes p and q,
 *   MASKA  : dword mask 3 << (2*p) selecting qword lane p of %ymm0,
 *   MASKB  : dword mask 3 << (2*q) selecting qword lane q of %ymm1.
 *   min -> %ymm0 lane p, max -> %ymm1 lane q, all other lanes untouched.
 *   %ymm2, %ymm3, %ymm4 are scratch.   (7 instructions)
 * -------------------------------------------------------------------- */
        .macro  CX_MIS IMM, MASKA, MASKB
        vpermq    $\IMM, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2
        vpermq    $\IMM, %ymm2, %ymm2
        vpblendd  $\MASKB, %ymm2, %ymm1, %ymm1
        vpblendd  $\MASKA, %ymm4, %ymm0, %ymm0
        .endm

        .text
        .p2align 4
        .globl  sort8
        .type   sort8, @function
sort8:
        shrq    $3, %rdi                /* number of 8 element groups */
        jz      .Lout                   /* defensive: n < 8 -> nothing to do */
        vmovdqu .Lflip1(%rip), %ymm10   /* 0x80 in every byte of qword lane 1 */
        vmovdqu .Lflip2(%rip), %ymm11   /* 0x80 in every byte of qword lane 2 */
        vmovdqu .Lflip3(%rip), %ymm12   /* 0x80 in every byte of qword lane 3 */

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0
        vmovdqu 32(%rsi), %ymm1

        /* --- sort the low four: (0,1)(2,3)(0,2)(1,3)(1,2) ------------- */
INTRA ymm0, 0xe1, ymm10                 /* (0,1) : swap lanes 0/1 */
INTRA ymm0, 0xb4, ymm12                 /* (2,3) : swap lanes 2/3 */
INTRA ymm0, 0xc6, ymm11                 /* (0,2) : swap lanes 0/2 */
INTRA ymm0, 0x6c, ymm12                 /* (1,3) : swap lanes 1/3 */
INTRA ymm0, 0xd8, ymm11                 /* (1,2) : swap lanes 1/2 */

        /* --- sort the high four: (4,5)(6,7)(4,6)(5,7)(5,6) ------------ */
INTRA ymm1, 0xe1, ymm10                 /* (4,5) : swap lanes 0/1 */
INTRA ymm1, 0xb4, ymm12                 /* (6,7) : swap lanes 2/3 */
INTRA ymm1, 0xc6, ymm11                 /* (4,6) : swap lanes 0/2 */
INTRA ymm1, 0x6c, ymm12                 /* (5,7) : swap lanes 1/3 */
INTRA ymm1, 0xd8, ymm11                 /* (5,6) : swap lanes 1/2 */

        /* --- merge: (0,4)(1,5)(2,6)(3,7)(2,4)(3,5)(1,2)(3,4)(5,6) ----- */
CX_ALIGN                                /* (0,4)(1,5)(2,6)(3,7) */
CX_MIS 0xc6, 0x30, 0x03                 /* (2,4) : ymm0 lane 2, ymm1 lane 0 */
CX_MIS 0x6c, 0xc0, 0x0c                 /* (3,5) : ymm0 lane 3, ymm1 lane 1 */
INTRA ymm0, 0xd8, ymm11                 /* (1,2) : ymm0 lanes 1/2 */
CX_MIS 0x27, 0xc0, 0x03                 /* (3,4) : ymm0 lane 3, ymm1 lane 0 */
INTRA ymm1, 0xd8, ymm11                 /* (5,6) : ymm1 lanes 1/2 */

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi
        decq    %rdi
        jne     .Lloop

.Lout:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .rodata
        .align 32
.Lflip1:
        .quad 0, 0x8080808080808080, 0, 0
.Lflip2:
        .quad 0, 0, 0x8080808080808080, 0
.Lflip3:
        .quad 0, 0, 0, 0x8080808080808080

        .section .note.GNU-stack,"",@progbits
