/* ---------------------------------------------------------------------------
   void sort8(long n, long *a);

   Sorts every consecutive group of 8 elements of a[] in place, in ascending
   order.  n is a positive multiple of 8.

   System V AMD64 ABI:   n in %rdi,  a in %rsi.

   Only VEX (AVX/AVX2) encodings are used; no call, no stack use, no AVX-512.

   Each 8-element block lives in two ymm registers

        %ymm0 = A = a[i  .. i+3]
        %ymm1 = B = a[i+4.. i+7]

   and is sorted with the 19-comparator network

        (0,1)(2,3) (0,2)(1,3) (1,2)                  <-- sort A
        (4,5)(6,7) (4,6)(5,7) (5,6)                  <-- sort B
        (0,4)(1,5)(2,6)(3,7)                         <-- lane-wise merge
        (2,4)(3,5)                                   <-+
        (3,4)(1,2)(5,6)                              <-+ final merge

   Every comparator makes use of the branch free identity

        vpcmpgtq  M = (A > B)          per lane all ones / all zeros
        T         = (A ^ B) & M
        min       = A ^ T
        max       = B ^ T

   No variable blend instruction is used: vpermq, vperm2i128 and vunpcklpd
   place the results of each comparator in exactly the lanes the network
   requires.  All shuffles stay inside one register (128-bit aligned pairs)
   so each comparator is a whole 4-lane computation whose unused lanes are
   discarded by the shuffle that fixes the order.

   scratch: %ymm2 (shuffled source), %ymm3 (mask), %ymm4 (A^B&mask),
            %ymm5 (min), %ymm6 (max), %ymm7 and %ymm8 (merge groups).
   --------------------------------------------------------------------------- */

        .text

        .globl  sort8
        .type   sort8, @function

sort8:
        leaq    (%rsi,%rdi,8), %rdx            /* one past the last element */
        cmpq    %rsi, %rdx
        jbe     .Ldone

        .p2align 4
.Lloop:
        vmovdqu  (%rsi),   %ymm0              /* A = a[i  .. i+3] */
        vmovdqu  32(%rsi), %ymm1              /* B = a[i+4.. i+7] */

/* =========================== sort A ==================================== */
/* (0,1)(2,3):  ymm2 = (A1 A0 A3 A2)                                       */
        vpermq      $0xB1, %ymm0, %ymm2
        vpcmpgtq    %ymm2, %ymm0, %ymm3        /* A > partner per lane      */
        vpxor       %ymm2, %ymm0, %ymm4
        vpand       %ymm3, %ymm4, %ymm4        /* X                         */
        vpxor       %ymm4, %ymm0, %ymm5        /* min per pair              */
        vpxor       %ymm4, %ymm2, %ymm6        /* max per pair              */
        vunpcklpd   %ymm6, %ymm5, %ymm0        /* (min01 max01 min23 max23) */

/* (0,2)(1,3):  ymm2 = (A2 A3 A0 A1)                                       */
        vpermq      $0x4E, %ymm0, %ymm2
        vpcmpgtq    %ymm2, %ymm0, %ymm3
        vpxor       %ymm2, %ymm0, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm0, %ymm5        /* (min02 min13 ... )        */
        vpxor       %ymm4, %ymm2, %ymm6        /* (max02 max13 ... )        */
        vperm2i128  $0x20, %ymm6, %ymm5, %ymm0 /* (min02 min13 max02 max13) */

/* (1,2):  ymm2 = (A0 A2 A1 A3)                                            */
        vpermq      $0xD8, %ymm0, %ymm2
        vpcmpgtq    %ymm2, %ymm0, %ymm3
        vpxor       %ymm2, %ymm0, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm0, %ymm5        /* (A0 min min A3)           */
        vpxor       %ymm4, %ymm2, %ymm6        /* (A0 max max A3)           */
        vperm2i128  $0x30, %ymm6, %ymm5, %ymm0 /* (A0 min max A3)           */

/* =========================== sort B ==================================== */
        vpermq      $0xB1, %ymm1, %ymm2
        vpcmpgtq    %ymm2, %ymm1, %ymm3
        vpxor       %ymm2, %ymm1, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm1, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vunpcklpd   %ymm6, %ymm5, %ymm1

        vpermq      $0x4E, %ymm1, %ymm2
        vpcmpgtq    %ymm2, %ymm1, %ymm3
        vpxor       %ymm2, %ymm1, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm1, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x20, %ymm6, %ymm5, %ymm1

        vpermq      $0xD8, %ymm1, %ymm2
        vpcmpgtq    %ymm2, %ymm1, %ymm3
        vpxor       %ymm2, %ymm1, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm1, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x30, %ymm6, %ymm5, %ymm1

/* ======================= merge (0,4)(1,5)(2,6)(3,7) ==================== */
        vpcmpgtq    %ymm1, %ymm0, %ymm3        /* A > B                     */
        vpxor       %ymm1, %ymm0, %ymm4        /* A ^ B                     */
        vpand       %ymm3, %ymm4, %ymm4        /* X                         */
        vpxor       %ymm4, %ymm0, %ymm0        /* min(A,B) per lane         */
        vpxor       %ymm4, %ymm1, %ymm1        /* max(A,B) per lane         */

/* ======================= merge (2,4)(3,5) ============================= */
/* ymm7 = (A2 A3 B0 B1)  = array lanes 2,3,4,5 (128-bit boundary pair)     */
        vperm2i128  $0x21, %ymm1, %ymm0, %ymm7
        vperm2i128  $0x30, %ymm1, %ymm0, %ymm8   /* ymm8 = (A0 A1 B2 B3)   */
        vpermq      $0x4E, %ymm7, %ymm2          /* ymm7 lanes (0,2),(1,3) */
        vpcmpgtq    %ymm2, %ymm7, %ymm3
        vpxor       %ymm2, %ymm7, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm7, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x20, %ymm6, %ymm5, %ymm7   /* sorted group           */
        vperm2i128  $0x20, %ymm7, %ymm8, %ymm0   /* A = (A0 A1 m24 m35)    */
        vperm2i128  $0x31, %ymm8, %ymm7, %ymm1   /* B = (M24 M35 B2 B3)    */

/* ======================= merge (3,4) ================================== */
/* ymm7 = (A2 A3 B0 B1) again; the pair (3,4) is lanes (1,2) of ymm7       */
        vperm2i128  $0x21, %ymm1, %ymm0, %ymm7
        vpermq      $0xD8, %ymm7, %ymm2
        vpcmpgtq    %ymm2, %ymm7, %ymm3
        vpxor       %ymm2, %ymm7, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm7, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x30, %ymm6, %ymm5, %ymm7   /* ymm7 = (A2 m34 M34 B1) */
        vperm2i128  $0x20, %ymm7, %ymm0, %ymm0   /* A = (A0 A1 A2 m34)     */
        vperm2i128  $0x31, %ymm1, %ymm7, %ymm1   /* B = (M34 B1 B2 B3)     */

/* ======================= merge (1,2) and (5,6) ======================== */
        vpermq      $0xD8, %ymm0, %ymm2
        vpcmpgtq    %ymm2, %ymm0, %ymm3
        vpxor       %ymm2, %ymm0, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm0, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x30, %ymm6, %ymm5, %ymm0

        vpermq      $0xD8, %ymm1, %ymm2
        vpcmpgtq    %ymm2, %ymm1, %ymm3
        vpxor       %ymm2, %ymm1, %ymm4
        vpand       %ymm3, %ymm4, %ymm4
        vpxor       %ymm4, %ymm1, %ymm5
        vpxor       %ymm4, %ymm2, %ymm6
        vperm2i128  $0x30, %ymm6, %ymm5, %ymm1

/* ------------------------------ store / next -------------------------- */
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
