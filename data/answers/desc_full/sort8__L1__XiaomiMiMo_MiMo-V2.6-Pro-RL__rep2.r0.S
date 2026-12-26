/*  sort8(long n, long *a)
 *
 *  Each group of 8 consecutive elements (a[8g] .. a[8g+7]) is sorted in
 *  place in ascending order (64 bit signed).  n > 0, n % 8 == 0.
 *
 *  Layout during a group (k = group index):
 *      ymm0 = a[8k+0..3]   (lanes 0..3)
 *      ymm1 = a[8k+4..7]   (lanes 0..3)
 *
 *  Bitonic sorting network:
 *      (1) sort a[0..3] ascending            (5 comparators)
 *      (2) sort a[4..7] ascending, reversed  (descending, 5 comparators)
 *      (3) bitonic merge:
 *          (i ,i+4), i=0..3                     (across the two registers)
 *          (0,2),(1,3) and (4,6),(5,7)          (inside one register)
 *          (0,1),(2,3) and (4,5),(6,7)
 *      every comparator keeps the smaller value at the lower index.
 *
 *  CXCHG vec,p,d:
 *      p permutes lane partners into identical lane positions; min/max are
 *      built with VPCMPGTQ + two VPBLENDVB; VSHUFPD immediate d picks
 *      min for lanes keeping the smaller value, max for the other lanes.
 */

        .text

        .macro  CXCHG   vec, p, d
        vpermq      $\p, \vec, %ymm2
        vpcmpgtq    %ymm2, \vec, %ymm3          /* mask = vec > t        */
        vpblendvb   %ymm3, %ymm2, \vec, %ymm4   /* min  = (vec>t)? t : vec */
        vpblendvb   %ymm3, \vec, %ymm2, %ymm5   /* max  = (vec>t)? vec : t */
        vshufpd     $\d, %ymm5, %ymm4, \vec
        .endm

        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .Ldone
        xorl    %ecx, %ecx

.Lloop:
        vmovdqu  (%rsi,%rcx,8), %ymm0
        vmovdqu  32(%rsi,%rcx,8), %ymm1

        /* ---- sort a[8k+0..3] ascending ------------------------------- */
        CXCHG  %ymm0, 0xB1, 0x0A        /* (0,1) (2,3)                   */
        CXCHG  %ymm0, 0x4E, 0x0C        /* (0,2) (1,3)                   */
        CXCHG  %ymm0, 0xD8, 0x0C        /* (1,2)                         */

        /* ---- sort a[8k+4..7] ascending, then reverse -> descending --- */
        CXCHG  %ymm1, 0xB1, 0x0A
        CXCHG  %ymm1, 0x4E, 0x0C
        CXCHG  %ymm1, 0xD8, 0x0C
        vpermq $0x1B, %ymm1, %ymm1

        /* ---- bitonic merge ------------------------------------------ */

        /* distance 4 : (0,4) (1,5) (2,6) (3,7) -> lanes across registers */
        vpcmpgtq  %ymm1, %ymm0, %ymm3            /* mask = ymm0 > ymm1   */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm4     /* min                  */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm5     /* max                  */
        vmovdqa   %ymm4, %ymm0
        vmovdqa   %ymm5, %ymm1

        /* distance 2 : (0,2) (1,3)  and  (4,6) (5,7)                    */
        CXCHG  %ymm0, 0x4E, 0x0C
        CXCHG  %ymm1, 0x4E, 0x0C

        /* distance 1 : (0,1) (2,3)  and  (4,5) (6,7)                    */
        CXCHG  %ymm0, 0xB1, 0x0A
        CXCHG  %ymm1, 0xB1, 0x0A

        vmovdqu  %ymm0, (%rsi,%rcx,8)
        vmovdqu  %ymm1, 32(%rsi,%rcx,8)

        addq    $8, %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
