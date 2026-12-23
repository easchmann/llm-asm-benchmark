/* ---------------------------------------------------------------------------
   void sort8(long n, long *a)

   Sorts every group of 8 consecutive 64-bit elements of a[] in ascending
   order, in place.  n is a positive multiple of 8.

   System V ABI:  n in %rdi, a in %rsi.
   Only AVX/AVX2 instructions are used; no other routine is called.

   Every block of 8 elements is held in two ymm registers

        %ymm0 : A = (x0, x1, x2, x3)      (elements 0..3)
        %ymm1 : B = (x4, x5, x6, x7)      (elements 4..7)

   and sorted with the classic 19-comparator sorting network

        (0,1)(2,3)(4,5)(6,7)
        (0,2)(1,3)(4,6)(5,7)
        (1,2)(5,6)
        (0,4)(1,5)(2,6)(3,7)
        (2,4)(3,5)
        (3,4)(1,2)(5,6)

   Each comparator moves the smaller value to the smaller index.
   %ymm2..%ymm5 are scratch (all caller-saved).
   --------------------------------------------------------------------------- */

        .text

/* ---------------------------------------------------------------------------
   AT&T operand order is the full reverse of Intel's operand order:

        vpcmpgtq    %src2, %src1, %dst              -> dst = (src1 > src2)?
        vpblendvpd  %mask, %val1, %val0, %dst       -> dst = mask ? val1 : val0
        vunpcklpd   %src2, %src1, %dst
        vperm2i128  $imm8, %src2, %src1, %dst
        vpermq      $imm8, %src2, %dst

   vperm2i128 selects the low half of the destination with the value
   0 = src1 low, 1 = src1 high, 2 = src2 low, 3 = src2 high, and likewise the
   high half of the destination with bits [7:4].
   --------------------------------------------------------------------------- */

/* make the lane pairs (0,1) and (2,3) of \reg ascending */
.macro SV_PAIR reg
        vpermq      $0xB1, %\reg, %ymm2         /* (l1 l0 l3 l2)                  */
        vpcmpgtq    %ymm2, %\reg, %ymm3         /* mask = \reg > fetched          */
        vpblendvpd  %ymm3, %ymm2, %\reg, %ymm4  /* min of each lane pair          */
        vpblendvpd  %ymm3, %\reg, %ymm2, %ymm2  /* max of each lane pair          */
        vunpcklpd   %ymm2, %ymm4, %\reg         /* (min0 max0 min2 max2)          */
.endm

/* make the lane pairs (0,2) and (1,3) of \reg ascending */
.macro SV_HALF reg
        vpermq      $0x4E, %\reg, %ymm2         /* (l2 l3 l0 l1)                  */
        vpcmpgtq    %ymm2, %\reg, %ymm3
        vpblendvpd  %ymm3, %ymm2, %\reg, %ymm4  /* (min0 min1 _   _  )            */
        vpblendvpd  %ymm3, %\reg, %ymm2, %ymm2  /* (_   _   max2 max3)            */
        vperm2i128  $0x30, %ymm2, %ymm4, %\reg  /* (min0 min1 max2 max3)          */
.endm

/* make the lane pair (1,2) of \reg ascending, lanes 0 and 3 unchanged */
.macro SV_MID reg
        vpermq      $0xD8, %\reg, %ymm2         /* (l0 l2 l1 l3)                  */
        vpcmpgtq    %ymm2, %\reg, %ymm3
        vpblendvpd  %ymm3, %ymm2, %\reg, %ymm4  /* (l0 min min l3)                */
        vpblendvpd  %ymm3, %\reg, %ymm2, %ymm2  /* (l0 max max l3)                */
        vperm2i128  $0x30, %ymm2, %ymm4, %\reg  /* (l0 min max l3)                */
.endm

        .globl  sort8
        .type   sort8, @function

sort8:
        leaq    (%rsi,%rdi,8), %rdx             /* rdx = a + n (end pointer)      */
        cmpq    %rsi, %rdx
        jbe     .Ldone                          /* nothing to do when n == 0      */

        .p2align 4
.Lloop:
        vmovdqu (%rsi),   %ymm0                 /* A = (x0 x1 x2 x3)              */
        vmovdqu 32(%rsi), %ymm1                 /* B = (x4 x5 x6 x7)              */

        /* ---- sort first half:  (x0,x1)(x2,x3) (x0,x2)(x1,x3) (x1,x2) ---- */
        SV_PAIR ymm0
        SV_HALF ymm0
        SV_MID  ymm0

        /* ---- sort second half: (x4,x5)(x6,x7) (x4,x6)(x5,x7) (x5,x6) ---- */
        SV_PAIR ymm1
        SV_HALF ymm1
        SV_MID  ymm1

        /* ---- merge 1: (x0,x4)(x1,x5)(x2,x6)(x3,x7)  (lane aligned) ------ */
        vpcmpgtq    %ymm1, %ymm0, %ymm3         /* mask  = A > B                  */
        vpblendvpd  %ymm3, %ymm0, %ymm1, %ymm2  /* ymm2  = lane-wise max(A,B)     */
        vpblendvpd  %ymm3, %ymm1, %ymm0, %ymm0  /* A     = lane-wise min(A,B)     */
        vmovdqa     %ymm2, %ymm1                /* B     = max                    */

        /* ---- merge 2: (x2,x4)(x3,x5) ------------------------------------ */
        vpermq      $0x4E, %ymm0, %ymm2         /* (A2 A3 A0 A1)                  */
        vpcmpgtq    %ymm1, %ymm2, %ymm3         /* lanes 0,1 : A2>B0, A3>B1       */
        vpblendvpd  %ymm3, %ymm1, %ymm2, %ymm4  /* lanes 0,1 = min(A2,B0|A3,B1)   */
        vpblendvpd  %ymm3, %ymm2, %ymm1, %ymm2  /* lanes 0,1 = max(A2,B0|A3,B1)   */
        vperm2i128  $0x20, %ymm4, %ymm0, %ymm0  /* A = (A0 A1 min min)            */
        vperm2i128  $0x30, %ymm1, %ymm2, %ymm1  /* B = (max max B2 B3)            */

        /* ---- merge 3: (x3,x4) ------------------------------------------ */
        vperm2i128  $0x21, %ymm1, %ymm0, %ymm4  /* ymm4 = (A2 A3 B0 B1)           */
        vpermq      $0xD8, %ymm4, %ymm2         /* ymm2 = (A2 B0 A3 B1)           */
        vpcmpgtq    %ymm2, %ymm4, %ymm3         /* lanes 1,2 : A3>B0, B0>A3       */
        vpblendvpd  %ymm3, %ymm2, %ymm4, %ymm5  /* (A2 min min B1)                */
        vpblendvpd  %ymm3, %ymm4, %ymm2, %ymm2  /* (A2 max max B1)                */
        vperm2i128  $0x30, %ymm2, %ymm5, %ymm4  /* ymm4 = (A2 min max B1)         */
        vperm2i128  $0x20, %ymm4, %ymm0, %ymm0  /* A = (A0 A1 A2 min)             */
        vperm2i128  $0x31, %ymm1, %ymm4, %ymm1  /* B = (max B1 B2 B3)             */

        /* ---- merge 4: (x1,x2)(x5,x6) ------------------------------------ */
        SV_MID  ymm0
        SV_MID  ymm1

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)

        addq    $64, %rsi
        cmpq    %rdx, %rsi
        jb      .Lloop

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
