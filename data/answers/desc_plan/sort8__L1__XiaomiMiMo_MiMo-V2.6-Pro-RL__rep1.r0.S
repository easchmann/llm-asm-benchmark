/*
 * void sort8(long n, long *a);
 *
 * Sorts every group of 8 consecutive 64-bit signed integers
 *     a[8g], a[8g+1], ... , a[8g+7]
 * into ascending order, in place.  Groups are independent.
 *
 * x86-64, System V ABI:  rdi = n, rsi = a.   GNU assembler, AT&T syntax.
 * Uses AVX2 only (no AVX-512).  Leaf function: no calls, no stack usage,
 * no callee-saved registers touched.
 *
 * Register usage
 *   rdi  = n
 *   rsi  = a (base, never modified)
 *   rdx  = pointer to the current group, + 64 bytes per iteration
 *   rcx  = number of remaining groups (n >> 3)
 *   ymm0 = yA : a[8g+0 .. 8g+3]   (lane k = a[8g+k])
 *   ymm1 = yB : a[8g+4 .. 8g+7]   (lane k = a[8g+4+k])
 *   ymm2 = scratch: y with two lanes swapped (vpermq)
 *   ymm3 = scratch: signed 64-bit compare mask
 *   ymm4 = scratch: element-wise minimum
 *   ymm5 = scratch: element-wise maximum
 *
 * vpermq lane selection immediate:  bits [2i+1:2i] = source lane for dest lane i
 *      identity   0xE4
 *      swap(0,1)  0xE1      swap(2,3)  0xB4      swap(0,2)  0xC6
 *      swap(1,3)  0x6C      swap(1,2)  0xD8      reverse    0x1B
 * vpblendd dword masks (lane q occupies dwords 2q, 2q+1):
 *      lane 0 = 0x03   lane 1 = 0x0C   lane 2 = 0x30   lane 3 = 0xC0
 */

        .text
        .globl  sort8
        .type   sort8,@function

/*
 * cmpx  y, t, m, lo, hi, perm, qm
 *
 * Compare/exchange of qword lanes p < q of y, result written back to y:
 *   lane p gets the minimum, lane q gets the maximum, lanes p,q only change.
 *
 *   t   = vpermq(y, perm)          (lanes p and q swapped, rest unchanged)
 *   m   = (y > t)   signed per 64-bit lane (all ones / all zeros)
 *   lo  = m ? t : y -> min at lanes p and q
 *   hi  = m ? y : t -> max at lanes p and q
 *   y   = blend(lo, hi) taking hi in lane q (static dword mask qm)
 *
 * AT&T operand order for the 4-operand AVX instruction is
 *   vpblendvb mask, THEN, ELSE, DEST   with DEST = (mask high bit) ? THEN : ELSE
 */
        .macro  cmpx    y, t, m, lo, hi, perm, qm
        vpermq    $\perm, \y, \t
        vpcmpgtq  \t, \y, \m
        vpblendvb \m, \t, \y, \lo
        vpblendvb \m, \y, \t, \hi
        vpblendd  $\qm, \hi, \lo, \y
        .endm

/*
 * sort4 y, t, m, lo, hi
 * Ascending sort of the 4 qwords held by y, using the 5-comparator
 * network (0,1) (2,3) (0,2) (1,3) (1,2) with min -> lower lane.
 */
        .macro  sort4   y, t, m, lo, hi
        cmpx \y, \t, \m, \lo, \hi, 0xE1, 0x0C       /* (0,1) */
        cmpx \y, \t, \m, \lo, \hi, 0xB4, 0xC0       /* (2,3) */
        cmpx \y, \t, \m, \lo, \hi, 0xC6, 0x30       /* (0,2) */
        cmpx \y, \t, \m, \lo, \hi, 0x6C, 0xC0       /* (1,3) */
        cmpx \y, \t, \m, \lo, \hi, 0xD8, 0x30       /* (1,2) */
        .endm

        .p2align 4
sort8:
        /* n must be a positive multiple of 8; the guards just make the
           trailing counter loop safe for any argument.  */
        test    %rdi, %rdi
        jle     .Ldone
        mov     %rdi, %rcx
        shr     $3, %rcx            /* number of groups of 8 */
        jz      .Ldone
        mov     %rsi, %rdx          /* pointer to current group */

        .p2align 4
.Lloop:
        vmovdqu (%rdx), %ymm0       /* a[8g]   .. a[8g+3] */
        vmovdqu 32(%rdx), %ymm1     /* a[8g+4] .. a[8g+7] */

        /* sort both 4-element halves */
        sort4   %ymm0, %ymm2, %ymm3, %ymm4, %ymm5
        sort4   %ymm1, %ymm2, %ymm3, %ymm4, %ymm5

        /* yB descending -> yA || yB is bitonic */
        vpermq  $0x1B, %ymm1, %ymm1

        /* bitonic merge, stage k = 4:  (i, i+4), i = 0..3
           all four comparators are lane aligned => one min/max stage */
        vpcmpgtq  %ymm1, %ymm0, %ymm2            /* mask = (yA > yB)      */
        vpblendvb %ymm2, %ymm0, %ymm1, %ymm3      /* ymm3 = max            */
        vpblendvb %ymm2, %ymm1, %ymm0, %ymm0      /* ymm0 = min            */
        vmovdqa   %ymm3, %ymm1                    /* ymm1 = max            */

        /* bitonic merge, stage k = 2:  (0,2) (1,3) in yA, (4,6) (5,7) in yB */
        cmpx %ymm0, %ymm2, %ymm3, %ymm4, %ymm5, 0xC6, 0x30
        cmpx %ymm0, %ymm2, %ymm3, %ymm4, %ymm5, 0x6C, 0xC0
        cmpx %ymm1, %ymm2, %ymm3, %ymm4, %ymm5, 0xC6, 0x30
        cmpx %ymm1, %ymm2, %ymm3, %ymm4, %ymm5, 0x6C, 0xC0

        /* bitonic merge, stage k = 1:  (0,1) (2,3) in yA, (4,5) (6,7) in yB */
        cmpx %ymm0, %ymm2, %ymm3, %ymm4, %ymm5, 0xE1, 0x0C
        cmpx %ymm0, %ymm2, %ymm3, %ymm4, %ymm5, 0xB4, 0xC0
        cmpx %ymm1, %ymm2, %ymm3, %ymm4, %ymm5, 0xE1, 0x0C
        cmpx %ymm1, %ymm2, %ymm3, %ymm4, %ymm5, 0xB4, 0xC0

        /* write the sorted group back */
        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)

        add     $64, %rdx
        dec     %rcx
        jnz     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
