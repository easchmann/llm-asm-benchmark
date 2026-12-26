/* ===========================================================================
   sort8 - sort each consecutive group of 8 elements (64-bit signed longs)
           of the array `a` into ascending order, in place.

   void sort8(long n, long *a)      n : %rdi  (positive multiple of 8)
                                    a : %rsi  (SYSV: n in rdi, a in rsi)

   Method: per group of 8, the flagged bitonic sorting network on two AVX2
   registers A = a0..a3 (ymm0) and B = a4..a7 (ymm1).

   Network (element indices, direction = where the smaller value goes):
     d1: (0,1)asc (2,3)desc | (4,5)desc (6,7)asc
     d2: (0,2)asc (1,3)asc  | (4,6)desc (5,7)desc
     d3: (0,1)asc (2,3)asc  | (4,5)desc (6,7)desc
         -> A sorted ascending, B sorted descending (bitonic-ready)
     d4: (0,4)(1,5)(2,6)(3,7) cross, smaller -> A, larger -> B
     d5: (0,2)(1,3)(4,6)(5,7) all asc
     d6: (0,1)(2,3)(4,5)(6,7) all asc -> group fully sorted

   Vector compare-exchange of lane pairs:
     P  = lane-permuted copy          (vpermq)
     C  = (X > P) signed              (vpcmpgtq)
     MIN = C ? P : X, MAX = C ? X : P (vpblendvb, dword-wise: pcmpgtq fills
          whole qwords, so mask bits are uniform across each pair of dwords)
     result lanes selected from MIN/MAX with one vpblendd, whose immediate
     encodes the direction of each pair (bit set = take the FIRST data
     operand, which carries MAX or MIN depending on the step direction).

   AT&T operand reminder used below:
     vpblendd $imm, %sA, %sB, %dst  ==>  dst dword = imm-bit ? %sA : %sB
     vpblendvb %m, %sA, %sB, %dst   ==>  dst dword = mask ? %sA : %sB
   =========================================================================== */

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function
sort8:
    mov     %rsi, %rdx              /* rdx = current group pointer            */
    lea     (%rsi,%rdi,8), %rcx     /* rcx = a + n*8 bytes (one past the end) */

.Lgroup:
    vmovdqu (%rdx), %ymm0           /* A = a0 a1 a2 a3                        */
    vmovdqu 32(%rdx), %ymm1         /* B = a4 a5 a6 a7                        */

    /* ---- d1 A: CE(0,1)ASC CE(2,3)DESC : lanes 0,3 = MIN; 1,2 = MAX ----- */
    vpermq    $0xB1, %ymm0, %ymm2   /* P = x1 x0 x3 x2                        */
    vpcmpgtq  %ymm2, %ymm0, %ymm3   /* C = X > P                              */
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4  /* MIN                             */
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5  /* MAX                             */
    vpblendd  $0x3C, %ymm5, %ymm4, %ymm0  /* l0=MIN l1=MAX l2=MAX l3=MIN     */

    /* ---- d1 B: CE(4,5)DESC CE(6,7)ASC : lanes 0,3 = MAX; 1,2 = MIN ----- */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xC3, %ymm5, %ymm4, %ymm1  /* l0=MAX l1=MIN l2=MIN l3=MAX     */

    /* ---- d2 A: CE(0,2)ASC CE(1,3)ASC : lanes 0,1 = MIN; 2,3 = MAX ------ */
    vpermq    $0x4E, %ymm0, %ymm2   /* P = x2 x3 x0 x1                        */
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0xF0, %ymm5, %ymm4, %ymm0

    /* ---- d2 B: CE(4,6)DESC CE(5,7)DESC : lanes 0,1 = MAX; 2,3 = MIN ---- */
    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xF0, %ymm4, %ymm5, %ymm1

    /* ---- d3 A: CE(0,1)ASC CE(2,3)ASC : lanes 0,2 = MIN; 1,3 = MAX ------ */
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0xCC, %ymm5, %ymm4, %ymm0

    /* ---- d3 B: CE(4,5)DESC CE(6,7)DESC : lanes 0,2 = MAX; 1,3 = MIN ---- */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xCC, %ymm4, %ymm5, %ymm1

    /* ---- d4: cross CE(0,4)(1,5)(2,6)(3,7), smaller -> A, larger -> B --- */
    vmovdqa   %ymm0, %ymm6          /* keep old A                             */
    vpcmpgtq  %ymm1, %ymm0, %ymm3   /* C = A > B (same qword lane)            */
    vpblendvb %ymm3, %ymm1, %ymm0, %ymm0  /* A = min(A,B)                    */
    vpblendvb %ymm3, %ymm6, %ymm1, %ymm1  /* B = max(A,B)                    */

    /* ---- d5 A: CE(0,2)ASC CE(1,3)ASC ----------------------------------- */
    vpermq    $0x4E, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0xF0, %ymm5, %ymm4, %ymm0

    /* ---- d5 B: CE(4,6)ASC CE(5,7)ASC ----------------------------------- */
    vpermq    $0x4E, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xF0, %ymm5, %ymm4, %ymm1

    /* ---- d6 A: CE(0,1)ASC CE(2,3)ASC ----------------------------------- */
    vpermq    $0xB1, %ymm0, %ymm2
    vpcmpgtq  %ymm2, %ymm0, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
    vpblendvb %ymm3, %ymm0, %ymm2, %ymm5
    vpblendd  $0xCC, %ymm5, %ymm4, %ymm0

    /* ---- d6 B: CE(4,5)ASC CE(6,7)ASC ----------------------------------- */
    vpermq    $0xB1, %ymm1, %ymm2
    vpcmpgtq  %ymm2, %ymm1, %ymm3
    vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
    vpblendvb %ymm3, %ymm1, %ymm2, %ymm5
    vpblendd  $0xCC, %ymm5, %ymm4, %ymm1

    /* ---- store sorted group -------------------------------------------- */
    vmovdqu   %ymm0, (%rdx)
    vmovdqu   %ymm1, 32(%rdx)

    add     $64, %rdx
    cmp     %rcx, %rdx
    jb      .Lgroup

    vzeroupper
    ret
.Lend_sort8:
    .size sort8, .Lend_sort8-sort8

    .section .note.GNU-stack,"",@progbits
