/* sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 longs (64-bit signed) of `a` into
 * ascending order, in place.  `n` is a positive multiple of 8.
 *
 * GNU as, AT&T syntax, System V x86-64.  Uses AVX2 only.
 * rdi = n, rsi = a.  No external calls, no stack frame.
 *
 * Sorting network: standard bitonic sorter for 8 elements (24 comparators),
 * applied to one group at a time (8 elements, up to 4 groups run through
 * the same code per loop iteration).  A group is kept in two registers:
 * lanes 0..3 in U, lanes 4..7 in V.  Comparators are only ever between
 * lanes that are both inside one half (implemented with a 64-bit-lane
 * permutation + compare + byte blend) or exactly 4 apart (implemented as
 * an aligned compare/min/max between U and V).
 *
 * Lane compare/swap used for intra-half comparators:
 *   p   = vpermq(R)              ; pair of lanes swapped
 *   m   = R > p  (vpcmpgtq)      ; lane-inflicted mask of "wrong order"
 *   sel = m ^ (ones in max-lane) ; outside lanes: m==0 -> keep R
 *   R   = blend(sel, p, R)       ; sel ? p : R
 */

        .section .rodata
        .align 32
        /* .LJk: all bits set in 64-bit lane k, zero elsewhere */
.LJ0:   .quad -1, 0, 0, 0
.LJ1:   .quad  0, -1, 0, 0
.LJ2:   .quad  0, 0, -1, 0
.LJ3:   .quad  0, 0,  0, -1

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

/* SWP R, IMM, J: one compar(exch) inside a 4-lane register.
 * IMM = VPERMQ control: the two involved lanes swapped, identity elsewhere.
 * J   = register lane that must hold the max afterwards.
 * Scratch: %ymm8 (permuted copy), %ymm9 (compare mask), %ymm10 (sel).
 */
        .macro  SWP R, IMM, J
        vpermq    $\IMM, \R, %ymm8          /* p = R with the pair swapped */
        vpcmpgtq  %ymm8, \R, %ymm9          /* m = R > p  (signed, 64-bit) */
        vmovdqu   .LJ\J(%rip), %ymm10       /* ones in the max lane        */
        vpxor     %ymm10, %ymm9, %ymm10     /* sel = m ^ (.LJ\J)           */
        vpblendvb %ymm10, %ymm8, \R, \R     /* R = sel ? p : R             */
        .endm

/* CROSS U, V: comparing U[k] with V[k] in every lane k: min -> U, max -> V.
 * Scratch: %ymm8, %ymm9.
 */
        .macro  CROSS U, V
        vpcmpgtq  \V, \U, %ymm9             /* m = U > V        */
        vpxor     \V, \U, %ymm8             /* d = U ^ V        */
        vpand     %ymm9, %ymm8, %ymm8       /* t = d & m        */
        vpxor     %ymm8, \U, \U             /* U ^= t  (minima) */
        vpxor     %ymm8, \V, \V             /* V ^= t  (maxima) */
        .endm

/* SORTG U, V: full bitonic sort of 8 longs, lanes 0..3 in \U, 4..7 in \V.
 * sinker = "max lands here". Comparators (i,j), a=asc, d=desc:
 *   P1: (0,1)a (2,3)d (4,5)d (6,7)a
 *   P2: (0,2)a (1,3)a (4,6)d (5,7)d
 *   P3: (0,1)a (2,3)a (4,5)d (6,7)d        (halves 0..3 asc, 4..7 desc)
 *   P4: (0,4)a (1,5)a (2,6)a (3,7)a        -> CROSS
 *   P5: (0,2)a (1,3)a (4,6)a (5,7)a
 *   P6: (0,1)a (2,3)a (4,5)a (6,7)a
 * VPERMQ controls: swap(0,1)=0xE1, swap(2,3)=0xB4, swap(0,2)=0xC6, swap(1,3)=0x6C
 *   (V-perm index = group lane - 4 for comparators in V).
 */
        .macro  SORTG U, V
        SWP \U, 0xE1, 1         /* (0,1) asc: max -> lane 1 */
        SWP \U, 0xB4, 2         /* (2,3) desc: max -> lane 2 */
        SWP \V, 0xE1, 0         /* (4,5) desc: max -> lane 4 */
        SWP \V, 0xB4, 3         /* (6,7) asc: max -> lane 7 */
        SWP \U, 0xC6, 2         /* (0,2) asc: max -> lane 2 */
        SWP \U, 0x6C, 3         /* (1,3) asc: max -> lane 3 */
        SWP \V, 0xC6, 0         /* (4,6) desc: max -> lane 4 */
        SWP \V, 0x6C, 1         /* (5,7) desc: max -> lane 5 */
        SWP \U, 0xE1, 1         /* (0,1) asc */
        SWP \U, 0xB4, 3         /* (2,3) asc: max -> lane 3 */
        SWP \V, 0xE1, 0         /* (4,5) desc: max -> lane 4 */
        SWP \V, 0xB4, 2         /* (6,7) desc: max -> lane 6 */
        CROSS \U, \V            /* (k,k+4) asc for k = 0..3 */
        SWP \U, 0xC6, 2         /* (0,2) asc */
        SWP \U, 0x6C, 3         /* (1,3) asc */
        SWP \V, 0xC6, 2         /* (4,6) asc */
        SWP \V, 0x6C, 3         /* (5,7) asc */
        SWP \U, 0xE1, 1         /* (0,1) asc */
        SWP \U, 0xB4, 3         /* (2,3) asc */
        SWP \V, 0xE1, 1         /* (4,5) asc */
        SWP \V, 0xB4, 3         /* (6,7) asc */
        .endm

sort8:
        mov     %rdi, %r8
        shr     $5, %r8                 /* r8 = n / 32 (4-group batches) */
        mov     %rdi, %rcx
        shr     $3, %rcx
        and     $3, %rcx                /* rcx = remaining groups (0..3) */
        test    %r8, %r8
        je      .Ltail

        .p2align 4
.Lbatch:
        vmovdqu   0(%rsi), %ymm0
        vmovdqu  32(%rsi), %ymm1
        vmovdqu  64(%rsi), %ymm2
        vmovdqu  96(%rsi), %ymm3
        vmovdqu 128(%rsi), %ymm4
        vmovdqu 160(%rsi), %ymm5
        vmovdqu 192(%rsi), %ymm6
        vmovdqu 224(%rsi), %ymm7

        SORTG   %ymm0, %ymm1
        SORTG   %ymm2, %ymm3
        SORTG   %ymm4, %ymm5
        SORTG   %ymm6, %ymm7

        vmovdqu %ymm0,   0(%rsi)
        vmovdqu %ymm1,  32(%rsi)
        vmovdqu %ymm2,  64(%rsi)
        vmovdqu %ymm3,  96(%rsi)
        vmovdqu %ymm4, 128(%rsi)
        vmovdqu %ymm5, 160(%rsi)
        vmovdqu %ymm6, 192(%rsi)
        vmovdqu %ymm7, 224(%rsi)

        add     $256, %rsi
        dec     %r8
        jne     .Lbatch

.Ltail:
        test    %rcx, %rcx
        je      .Ldone
        .p2align 4
.Ltloop:
        vmovdqu   0(%rsi), %ymm0
        vmovdqu  32(%rsi), %ymm1
        SORTG   %ymm0, %ymm1
        vmovdqu %ymm0,   0(%rsi)
        vmovdqu %ymm1,  32(%rsi)
        add     $64, %rsi
        dec     %rcx
        jne     .Ltloop

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
