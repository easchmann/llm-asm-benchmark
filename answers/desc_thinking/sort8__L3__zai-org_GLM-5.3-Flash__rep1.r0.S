/* ===========================================================================
   sort8 - sort each consecutive group of 8 elements (64-bit signed longs)
           of the array `a` into ascending order, in place.

   void sort8(long n, long *a)      n : %rdi  (positive multiple of 8)
                                    a : %rsi

   Method: per group of 8 elements, a bitonic sorting network operating on
   two AVX2 256-bit registers (A = a0..a3, B = a4..a7).

   Compare-exchange between two qword lanes:
     P = lane-swapped copy        (vpermq)
     C = (x > P) signed           (vpcmpgtq)
     MIN = C ? P : x              (vpblendvb)
     MAX = C ? x : P              (vpblendvb)
   The MIN/MAX vectors hold the min/max of every touched pair in both
   involved lanes, so the final register is rebuilt with one vpblendd
   whose immediate encodes the direction (ASC / DESC) of each pair.
   =========================================================================== */

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    mov     %rsi, %rdx              /* rdx = current group pointer          */
    lea     (%rsi,%rdi,8), %rcx     /* rcx = a + n*8 bytes (one past end)   */

.Lgroup:
    vmovdqu (%rdx), %ymm0           /* A = a0 a1 a2 a3                      */
    vmovdqu 32(%rdx), %ymm1         /* B = a4 a5 a6 a7                      */

    /* ---- A: CE(0,1,ASC), CE(2,3,DESC) : lanes0=min,1=max,2=max,3=min ---- */
    vpermq    $0xB1, %ymm0, %ymm2   /* P = a1 a0 a3 a2                      */
    vpcmpgtq  %ymm2, %ymm0, %ymm3   /* C = A > P                            */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* MIN                           */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5  /* MAX                           */
    vpblendd  $0xC3, %ymm5, %ymm4, %ymm0  /* lanes 0,3 <- MIN; 1,2 <- MAX */

    /* ---- A: CE(0,2,ASC), CE(1,3,ASC) : lanes0,1=min; 2,3=max ----------- */
    vpermq    $0x4E, %ymm0, %ymm2   /* P = a2 a3 a0 a1                      */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0x0F, %ymm5, %ymm4, %ymm0

    /* ---- A: CE(0,1,ASC), CE(2,3,ASC) : lanes0,2=min; 1,3=max ----------- */
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0x33, %ymm5, %ymm4, %ymm0

    /* ---- B: CE(4,5,DESC) = B(0,1)DESC, CE(6,7,ASC) = B(2,3)ASC --------- */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0x3C, %ymm5, %ymm4, %ymm1  /* MIN in lanes 1,2 */

    /* ---- B: CE(4,6,DESC) = B(0,2)DESC, CE(5,7,DESC) = B(1,3)DESC ------- */
    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xF0, %ymm5, %ymm4, %ymm1  /* MIN in lanes 2,3 */

    /* ---- B: CE(4,5,DESC), CE(6,7,DESC) : all DESC (MIN in lanes 1,3) --- */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xCC, %ymm5, %ymm4, %ymm1

    /* ---- cross merge: CE(0,4),(1,5),(2,6),(3,7) all ASC ---------------- */
    vmovdqa   %ymm0, %ymm6          /* keep old A                           */
    vpcmpgtq  %ymm1, %ymm0, %ymm3   /* C = A > B                            */
    vpblendvb %ymm3, %ymm1, %ymm0, %ymm0  /* A = min(A,B)  (same lanes)    */
    vpblendvb %ymm3, %ymm6, %ymm1, %ymm1  /* B = max(A,B)                  */

    /* ---- A: CE(0,2),(1,3) ASC ------------------------------------------ */
    vpermq    $0x4E, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0x0F, %ymm5, %ymm4, %ymm0

    /* ---- A: CE(0,1),(2,3) ASC ------------------------------------------ */
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0x33, %ymm5, %ymm4, %ymm0

    /* ---- B: CE(4,6),(5,7) ASC ------------------------------------------ */
    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0x0F, %ymm5, %ymm4, %ymm1

    /* ---- B: CE(4,5),(6,7) ASC ------------------------------------------ */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0x33, %ymm5, %ymm4, %ymm1

    /* ---- store sorted group -------------------------------------------- */
    vmovdqu   %ymm0, (%rdx)
    vmovdqu   %ymm1, 32(%rdx)

    add     $64, %rdx
    cmp     %rcx, %rdx
    jb      .Lgroup

    ret
.Lend_sort8:
    .size sort8, .Lend_sort8-sort8

    .section .note.GNU-stack,"",@progbits
