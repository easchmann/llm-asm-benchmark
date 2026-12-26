/* sort8.s — sort each consecutive group of 8 elements of type long ascending, in place.
 * GNU assembler, AT&T syntax, x86-64 System V. Uses AVX2 (no AVX-512).
 *
 * Plan corrections applied during implementation:
 *  1. The plan's "Primitive B" (B1 / 4E / B1 all-ascending) is NOT a valid
 *     4-element sorting network for arbitrary input (counterexample 1,4,2,3:
 *     two ascending runs concatenated are not bitonic). The classic
 *     5-comparator network CE(0,1),(2,3) ; CE(0,2),(1,3) ; CE(1,2) is used instead
 *     (B1 / 4E / D8 rounds).
 *  2. The plan's primitive compared permuted copies but never put the "max"
 *     back into the partner lane. Fixed here: after a vpermq + vpcmpgtq,
 *     the per-lane min and per-lane max vectors are each invariant under the
 *     same qword permutation, so the ascending compare-exchange result is just
 *     a per-qword-lane blend of min and max with a CONSTANT mask, which is kept
 *     in registers YMM4/YMM5/YMM6.
 */

    .text
    .globl  sort8
    .type   sort8, @function
    .p2align 4

/* ROUND imm, K, V :  ascending bitonic compare-exchange round on vector V.
 *  imm: vpermq immediate (the qword-lane permutation sigma)
 *  K  : constant blend register; K selects the per-lane MAX source exactly
 *       on those lanes that must receive the maximum of the CE pair.
 *  Invariant used: after computing per-lane min/max of V and perm(V), the
 *  min is identical on both lanes of each CE pair, likewise the max, so a
 *  constant-arg vpblendvb places min/max into the correct lanes.
 *  Scratch: %ymm2 (perm copy -> max vector), %ymm3 (cmp mask), %ymm7 (min).
 */
.macro  ROUND imm, K, V
    vpermq    $\imm, \V, %ymm2         /* ymm2 = perm(V)          */
    vpcmpgtq  %ymm2, \V, %ymm3          /* ymm3 = (V > tmp), signed */
    vpblendvb %ymm3, %ymm2, \V, %ymm7   /* ymm7 = per-lane MIN      */
    vpblendvb %ymm3, \V, %ymm2, %ymm2   /* ymm2 = per-lane MAX      */
    vpblendvb \K, %ymm2, %ymm7, \V      /* V     = K ? max : min    */
.endm

sort8:
    /* RDI = n (elements), RSI = a. Loop end = a + 8*n bytes. */
    lea       (%rsi,%rdi,8), %rax

    /* Per-qword-lane blend masks selecting where the MAX goes (ascending).
     * Lanes are qwords 0..3 of a YMM.
     *   c1: max at lanes {1,3}  -> for the B1 CE pairs (0,1),(2,3)
     *   c2: max at lanes {2,3}  -> for the 4E CE pairs (0,2),(1,3)
     *   c3: max at lane  {2}    -> for the D8 CE pair   (1,2)
     */
    vmovdqa   .Lc1(%rip), %ymm4
    vmovdqa   .Lc2(%rip), %ymm5
    vmovdqa   .Lc3(%rip), %ymm6

.Lloop:
    /* YMM0 = elements 0..3, YMM1 = elements 4..7 of the current group */
    vmovdqu   (%rsi),  %ymm0
    vmovdqu   32(%rsi), %ymm1

    /* Sort YMM0 ascending (5-comparator network as 3 vector rounds) */
    ROUND 0xB1, %ymm4, %ymm0
    ROUND 0x4E, %ymm5, %ymm0
    ROUND 0xD8, %ymm6, %ymm0

    /* Sort YMM1 ascending, then lane-reverse so it is DESCENDING;
     * [YMM0 | YMM1] is now bitonic. */
    ROUND 0xB1, %ymm4, %ymm1
    ROUND 0x4E, %ymm5, %ymm1
    ROUND 0xD8, %ymm6, %ymm1
    vpermq    $0x1B, %ymm1, %ymm1

    /* Bitonic merge across halves: CE(position i, i+4) for i=0..3,
     * min -> YMM0, max -> YMM1. */
    vmovdqa   %ymm0, %ymm7
    vpcmpgtq  %ymm1, %ymm0, %ymm2      /* mask = (YMM0 > YMM1) */
    vpblendvb %ymm2, %ymm1, %ymm0, %ymm0  /* YMM0 = min */
    vpblendvb %ymm2, %ymm7, %ymm1, %ymm1  /* YMM1 = max (from original YMM0) */

    /* Each half is bitonic: finish with length-4 bitonic merges
     * (CE(0,2),(1,3) then CE(0,1),(2,3), all ascending). */
    ROUND 0x4E, %ymm5, %ymm0
    ROUND 0x4E, %ymm5, %ymm1
    ROUND 0xB1, %ymm4, %ymm0
    ROUND 0xB1, %ymm4, %ymm1

    vmovdqu   %ymm0, (%rsi)
    vmovdqu   %ymm1, 32(%rsi)

    add       $64, %rsi
    cmp       %rax, %rsi
    jb        .Lloop

    vzeroupper
    ret

    .size   sort8, .-sort8

    .section .rodata
    .balign 32
/* max selected on qword lanes 1 and 3 */
.Lc1: .quad 0, -1, 0, -1
/* max selected on qword lanes 2 and 3 */
.Lc2: .quad 0, 0, -1, -1
/* max selected on qword lane 2 only */
.Lc3: .quad 0, 0, -1, 0
