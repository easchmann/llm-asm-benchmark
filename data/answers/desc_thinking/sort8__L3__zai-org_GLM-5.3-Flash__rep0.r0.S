/* sort8.S - GNU assembler, AT&T syntax, x86-64 System V
 *
 * void sort8(long n, long *a)      rdi = n (positive multiple of 8), rsi = a
 *
 * Sorts every consecutive group of 8 longs into ascending order, in place.
 *
 * Per group of 8 elements (64 bytes), loaded as two vectors:
 *       X = %ymm0 = ( a[0], a[1], a[2], a[3] )
 *       Y = %ymm1 = ( a[4], a[5], a[6], a[7] )
 *
 * The 8-element network used (compare-exchange puts min at lower position):
 *   the odd-even sorting network on (0..3) ascending,
 *   the same network mirrored to descending on (4..7),
 *   then the classic bitonic merge of X (ascending) and Y (descending):
 *       CE(0,4)(1,5)(2,6)(3,7), CE(0,2)(1,3)(4,6)(5,7), CE(0,1)(2,3)(4,5)(6,7).
 * Since every phase acts either on index-aligned qwords of X and Y, or on
 * qword pairs with identical relative position in both registers, all
 * comparators of a phase share one shuffle/comparison/blend sequence.
 *
 * No 64-bit integer min/max exists in AVX2, so min/max are built from the
 * signed comparison mask (vpcmpgtq): where mask set -> src3 of vblendvpd.
 * Registers: %ymm2 = permuted copy, %ymm3 = mask, %ymm4/%ymm5 = min/max temps.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4

/* ST1: compare-exchange pairs (qw0,qw1) and (qw2,qw3) of r (dir 0=asc 1=desc) */
.macro ST1 r, d
        vpermq    $0xB1, \r, %ymm2              /* (qw1,qw0,qw3,qw2)          */
        vpcmpgtq  %ymm2, \r, %ymm3              /* mask = r > perm            */
        vblendvpd %ymm3, %ymm2, \r, %ymm4       /* ymm4 = min (duplicated)    */
        vblendvpd %ymm3, \r, %ymm2, %ymm5       /* ymm5 = max (duplicated)    */
.if \d
        vshufpd   $0x0A, %ymm4, %ymm5, \r       /* (max,min,max,min)          */
.else
        vshufpd   $0x0A, %ymm5, %ymm4, \r       /* (min,max,min,max)          */
.endif
.endm

/* ST2: compare-exchange pairs (qw0,qw2) and (qw1,qw3) of r */
.macro ST2 r, d
        vpermq    $0x4E, \r, %ymm2              /* (qw2,qw3,qw0,qw1)          */
        vpcmpgtq  %ymm2, \r, %ymm3
        vblendvpd %ymm3, %ymm2, \r, %ymm4       /* min                        */
        vblendvpd %ymm3, \r, %ymm2, %ymm5       /* max                        */
.if \d
        vshufpd   $0x0C, %ymm4, %ymm5, \r       /* (max,max,min,min)          */
.else
        vshufpd   $0x0C, %ymm5, %ymm4, \r       /* (min,min,max,max)          */
.endif
.endm

/* ST3: compare-exchange pair (qw1,qw2) of r */
.macro ST3 r, d
        vpermq    $0xD8, \r, %ymm2              /* (qw0,qw2,qw1,qw3)          */
        vpcmpgtq  %ymm2, \r, %ymm3
        vblendvpd %ymm3, %ymm2, \r, %ymm4       /* min                        */
        vblendvpd %ymm3, \r, %ymm2, %ymm5       /* max                        */
.if \d
        vshufpd   $0x02, %ymm5, %ymm4, \r       /* (-,max,min,-)              */
.else
        vshufpd   $0x04, %ymm5, %ymm4, \r       /* (-,min,max,-)              */
.endif
.endm

/* MCE: index-aligned compare-exchange (qw_i of lo, qw_i of hi): min->lo, max->hi */
.macro MCE lo, hi
        vpcmpgtq  \hi, \lo, %ymm3               /* mask = lo > hi             */
        vblendvpd %ymm3, \lo, \hi, %ymm5        /* ymm5 = max                 */
        vblendvpd %ymm3, \hi, \lo, \lo          /* lo   = min                 */
        vmovapd   %ymm5, \hi
.endm

sort8:
        mov     %rdi, %rax
        shr     $3, %rax                      /* number of groups = n / 8   */

.Lloop:
        vmovdqu (%rsi), %ymm0                 /* X = a[0..3]                */
        vmovdqu 32(%rsi), %ymm1               /* Y = a[4..7]                */

                                              /* sort halves:
                                                 X ascending, Y descending   */
        ST1     %ymm0, 0
        ST1     %ymm1, 1

        ST2     %ymm0, 0
        ST2     %ymm1, 1

        ST3     %ymm0, 0
        ST3     %ymm1, 1
                                              /* X asc then Y desc is bitonic */

        MCE     %ymm0, %ymm1                  /* CE (i, i+4): min -> X      */

        ST2     %ymm0, 0                      /* bitonic merge step 2       */
        ST2     %ymm1, 0

        ST1     %ymm0, 0                      /* bitonic merge step 3       */
        ST1     %ymm1, 0

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

        add     $64, %rsi
        dec     %rax
        jnz     .Lloop
        ret

        .size   sort8, .-sort8
