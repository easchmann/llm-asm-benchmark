/*
    sort8.S  --  void sort8(long n, long *a)

    System V AMD64 ABI:  n -> %rdi,  a -> %rsi.
    n is a positive multiple of 8 at run time.

    Sorts each consecutive group of 8 elements of a[] into ascending
    order, in place.

    Algorithm: AVX2 bitonic sorting network.  Each 64-byte block is
    loaded into two ymm registers, 4 int64 lanes each:

        %ymm0 = a[0..3]   %ymm1 = a[4..7]     (lane i = element i)

    Network applied per block:

        1. bitonic sort of a[0..3] ascending   (in %ymm0)
        2. bitonic sort of a[4..7] descending  (in %ymm1)
        3. half-cleaner: elementwise min -> %ymm0, max -> %ymm1
        4. bitonic merge of each sorted 4-lane half (ascending)

    All comparisons are signed 64-bit (vpcmpgtq).  Uses only AVX2,
    no AVX-512, no function calls.

    Clobbers: %rsi, %rdx, %rax, %ymm0-%ymm6  (all caller-saved).

    Lane shuffling notes (VPERMQ immediates select source qwords 0..3):
      0xB1: [x1, x0, x3, x2]   pairwise swap (0<->1, 2<->3)
      0x4E: [x2, x3, x0, x1]   cross alignment
      0xA0: [v0, v0, v2, v2]   broadcast-lane mask building
      0x44: [v0, v1, v0, v1]
      0xB4: swap qwords 2,3 only
      0xE1: swap qwords 0,1 only
*/

        .p2align 4
        .text
        .globl sort8
        .type   sort8, @function

/* Pairing (0,1)&(2,3), ascending:
     lane0 = min(x0,x1), lane1 = max(x0,x1), lane2 = min(x2,x3), lane3 = max(x2,x3) */
.macro PC01_23_ASC x
    vpermq    $0xB1, \x, %ymm4            /* t = [x1,x0,x3,x2]                */
    vpcmpgtq  %ymm4, \x, %ymm5            /* raw = [x0>x1, x1>x0, x2>x3, x3>x2] */
    vpermq    $0xA0, %ymm5, %ymm5         /* m   = [c01, c01, c23, c23]        */
    vpblendvb %ymm5, %ymm4, \x, \x        /* x = (m ? t : x)                    */
.endm

/* Pairing (0,1)&(2,3), descending:
     lane0 = max(x0,x1), lane1 = min(x0,x1), lane2 = max(x2,x3), lane3 = min(x2,x3) */
.macro PC01_23_DESC x
    vpermq    $0xB1, \x, %ymm4
    vpcmpgtq  %ymm4, \x, %ymm5
    vpermq    $0xA0, %ymm5, %ymm5
    vpblendvb %ymm5, \x, %ymm4, \x        /* x = (m ? x : t)                    */
.endm

/* Pairing (0,2)&(1,3), ascending:
     lane0 = min(x0,x2), lane1 = min(x1,x3), lane2 = max(x0,x2), lane3 = max(x1,x3) */
.macro PC02_13_ASC x
    vpermq    $0x4E, \x, %ymm4            /* t = [x2,x3,x0,x1]                  */
    vpcmpgtq  %ymm4, \x, %ymm5            /* raw = [x0>x2, x1>x3, x2>x0, x3>x1]  */
    vpermq    $0x44, %ymm5, %ymm5         /* m   = [c02, c13, c02, c13]         */
    vpblendvb %ymm5, %ymm4, \x, \x        /* x = (m ? t : x)                    */
.endm

/* Pairing (0,2)&(1,3), descending:
     lane0 = max(x0,x2), lane1 = max(x1,x3), lane2 = min(x0,x2), lane3 = min(x1,x3) */
.macro PC02_13_DESC x
    vpermq    $0x4E, \x, %ymm4
    vpcmpgtq  %ymm4, \x, %ymm5
    vpermq    $0x44, %ymm5, %ymm5
    vpblendvb %ymm5, \x, %ymm4, \x        /* x = (m ? x : t)                    */
.endm

/* Full-register compare-exchange (all 4 lanes independently):
     min goes to minreg, max goes to maxreg. */
.macro CMPX minreg, maxreg
    vpcmpgtq  \maxreg, \minreg, %ymm5     /* m = (minreg > maxreg) per lane     */
    vpxor     %ymm6, %ymm5, %ymm5         /* ~m                                 */
    vpblendvb %ymm5, \minreg, \maxreg, %ymm4   /* ymm4 = min                    */
    vpblendvb %ymm5, \maxreg, \minreg, \maxreg /* maxreg = max                  */
    vmovdqa   %ymm4, \minreg              /* minreg = min                       */
.endm

sort8:
    movq      %rdi, %rdx                  /* %rdi = n (longs)                   */
    shrq      $3, %rdx                    /* number of 8-element blocks         */
    testq     %rdx, %rdx
    jz        .Ldone
    vpcmpeqd  %ymm6, %ymm6, %ymm6         /* %ymm6 = all-ones constant          */

.Lloop:
    vmovdqu   0(%rsi),  %ymm0             /* [a[0],a[1],a[2],a[3]] (don't care order) */
    vmovdqu   32(%rsi), %ymm1             /* [a[4],a[5],a[6],a[7]]              */

    /* ---- bitonic sort of elements 0..3, ascending ----
       comparators: (0,1)a (2,3)d | (0,2)a (1,3)a | (0,1)a (2,3)a   */
    PC01_23_ASC %ymm0
    vpermq    $0xB4, %ymm0, %ymm0         /* (2,3): ascending -> descending     */
    PC02_13_ASC %ymm0
    PC01_23_ASC %ymm0

    /* ---- bitonic sort of elements 4..7, descending ----
       comparators: (0,1)d (2,3)a | (0,2)d (1,3)d | (0,1)d (2,3)d   */
    PC01_23_ASC %ymm1
    vpermq    $0xE1, %ymm1, %ymm1         /* (0,1): ascending -> descending     */
    PC02_13_DESC %ymm1
    PC01_23_DESC %ymm1

    /* ---- bitonic merge of [0..3 | 4..7], ascending ----
       half-cleaner: min of each pair -> %ymm0, max -> %ymm1           */
    CMPX      %ymm0, %ymm1
    /* merge4 ascending in lower half (elements 0..3) */
    PC02_13_ASC %ymm0
    PC01_23_ASC %ymm0
    /* merge4 ascending in upper half (elements 4..7) */
    PC02_13_ASC %ymm1
    PC01_23_ASC %ymm1

    vmovdqu   %ymm0, 0(%rsi)
    vmovdqu   %ymm1, 32(%rsi)

    addq      $64, %rsi
    decq      %rdx
    jnz       .Lloop

.Ldone:
    vzeroupper
    ret

    .size sort8, .-sort8
