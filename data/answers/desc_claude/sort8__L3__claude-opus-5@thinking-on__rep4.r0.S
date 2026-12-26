/* call-id: 903261 */
/* void sort8(long n, long *a)
 *
 * Sorts every consecutive group of 8 longs of a[] ascending, in place.
 *
 * Strategy:
 *   Four groups (32 longs = 8 YMM registers) are processed at a time.
 *   The 4x8 block is transposed so that YMM register "i" holds element i
 *   of the four groups.  Then a Batcher odd-even merge sorting network
 *   (19 comparators, depth 6) is run with vpcmpgtq/vpblendvb, which sorts
 *   the four groups simultaneously.  Finally the block is transposed back.
 *
 *   Tails (n not a multiple of 32) are handled by re-running the block on
 *   the last 32 elements (re-sorting already sorted groups is harmless).
 *   For n < 32 the data is copied into a zero-padded 32-element stack
 *   buffer, sorted there and copied back.
 */

        .text

/* ---- 4x4 transpose of 64-bit elements, in place ------------------------ *
 * (A,B,C,D) are the matrix rows, (T0..T3) are scratch registers.          */
.macro  T4      A, B, C, D, T0, T1, T2, T3
        vpunpcklqdq     \B, \A, \T0             /* [a0 b0 a2 b2] */
        vpunpckhqdq     \B, \A, \T1             /* [a1 b1 a3 b3] */
        vpunpcklqdq     \D, \C, \T2             /* [c0 d0 c2 d2] */
        vpunpckhqdq     \D, \C, \T3             /* [c1 d1 c3 d3] */
        vperm2i128      $0x20, \T2, \T0, \A     /* [a0 b0 c0 d0] */
        vperm2i128      $0x20, \T3, \T1, \B     /* [a1 b1 c1 d1] */
        vperm2i128      $0x31, \T2, \T0, \C     /* [a2 b2 c2 d2] */
        vperm2i128      $0x31, \T3, \T1, \D     /* [a3 b3 c3 d3] */
.endm

/* ---- vector compare-exchange: I gets the min, J gets the max ---------- *
 * scratch: ymm8 (mask), ymm9 (temp)                                      */
.macro  CMPX    I, J
        vpcmpgtq        \J, \I, %ymm8           /* mask = (I >  J) */
        vpblendvb       %ymm8, \I, \J, %ymm9    /* tmp  = mask ? I : J  = max */
        vpblendvb       %ymm8, \J, \I, \I       /* I    = mask ? J : I  = min */
        vmovdqa         %ymm9, \J
.endm

/* ---- sort 4 consecutive groups of 8 longs at [BASE] ------------------- */
.macro  BLOCK   BASE
        vmovdqu           0(\BASE), %ymm0       /* g0[0..3] */
        vmovdqu          32(\BASE), %ymm1       /* g0[4..7] */
        vmovdqu          64(\BASE), %ymm2       /* g1[0..3] */
        vmovdqu          96(\BASE), %ymm3       /* g1[4..7] */
        vmovdqu         128(\BASE), %ymm4       /* g2[0..3] */
        vmovdqu         160(\BASE), %ymm5       /* g2[4..7] */
        vmovdqu         192(\BASE), %ymm6       /* g3[0..3] */
        vmovdqu         224(\BASE), %ymm7       /* g3[4..7] */

        /* transpose: ymm0,2,4,6 -> elements 0,1,2,3 ; ymm1,3,5,7 -> 4,5,6,7 */
        T4      %ymm0, %ymm2, %ymm4, %ymm6, %ymm8, %ymm9, %ymm10, %ymm11
        T4      %ymm1, %ymm3, %ymm5, %ymm7, %ymm8, %ymm9, %ymm10, %ymm11

        /* element i  ->  register:
         *   e0=ymm0  e1=ymm2  e2=ymm4  e3=ymm6
         *   e4=ymm1  e5=ymm3  e6=ymm5  e7=ymm7
         */
        /* layer 1: (0,1)(2,3)(4,5)(6,7) */
        CMPX    %ymm0, %ymm2
        CMPX    %ymm4, %ymm6
        CMPX    %ymm1, %ymm3
        CMPX    %ymm5, %ymm7
        /* layer 2: (0,2)(1,3)(4,6)(5,7) */
        CMPX    %ymm0, %ymm4
        CMPX    %ymm2, %ymm6
        CMPX    %ymm1, %ymm5
        CMPX    %ymm3, %ymm7
        /* layer 3: (1,2)(5,6) */
        CMPX    %ymm2, %ymm4
        CMPX    %ymm3, %ymm5
        /* layer 4: (0,4)(1,5)(2,6)(3,7) */
        CMPX    %ymm0, %ymm1
        CMPX    %ymm2, %ymm3
        CMPX    %ymm4, %ymm5
        CMPX    %ymm6, %ymm7
        /* layer 5: (2,4)(3,5) */
        CMPX    %ymm4, %ymm1
        CMPX    %ymm6, %ymm3
        /* layer 6: (1,2)(3,4)(5,6) */
        CMPX    %ymm2, %ymm4
        CMPX    %ymm6, %ymm1
        CMPX    %ymm3, %ymm5

        /* transpose back */
        T4      %ymm0, %ymm2, %ymm4, %ymm6, %ymm8, %ymm9, %ymm10, %ymm11
        T4      %ymm1, %ymm3, %ymm5, %ymm7, %ymm8, %ymm9, %ymm10, %ymm11

        vmovdqu         %ymm0,   0(\BASE)
        vmovdqu         %ymm1,  32(\BASE)
        vmovdqu         %ymm2,  64(\BASE)
        vmovdqu         %ymm3,  96(\BASE)
        vmovdqu         %ymm4, 128(\BASE)
        vmovdqu         %ymm5, 160(\BASE)
        vmovdqu         %ymm6, 192(\BASE)
        vmovdqu         %ymm7, 224(\BASE)
.endm

        .globl  sort8
        .type   sort8, @function
        .align  16
sort8:
        /* rdi = n (positive multiple of 8), rsi = a */
        push    %rbx
        push    %r12

        xor     %ebx, %ebx                      /* rbx = 0 : no copy-back */
        cmp     $32, %rdi
        jae     .Lmain

/* ---------------- n < 32 : work in a padded stack buffer --------------- */
        mov     %rsi, %rbx                      /* remember real array */
        mov     %rdi, %r12                      /* remember real n     */
        sub     $288, %rsp
        lea     31(%rsp), %rax
        and     $-32, %rax                      /* 32-byte aligned, 256 bytes */

        xor     %ecx, %ecx
1:      mov     (%rbx,%rcx,8), %rdx
        mov     %rdx, (%rax,%rcx,8)
        inc     %rcx
        cmp     %rdi, %rcx
        jb      1b
2:      movq    $0, (%rax,%rcx,8)               /* pad whole dummy groups */
        inc     %rcx
        cmp     $32, %rcx
        jb      2b

        mov     %rax, %rsi
        mov     $32, %edi

/* ---------------- main loop over blocks of 4 groups ------------------- */
.Lmain:
        mov     %rsi, %rax                      /* rax = current block ptr */
        lea     -256(%rsi,%rdi,8), %r11         /* r11 = last block start  */

        .align  16
.Lloop:
        BLOCK   %rax

        cmp     %r11, %rax
        je      .Lfin
        add     $256, %rax
        cmp     %r11, %rax
        jbe     .Lloop
        mov     %r11, %rax                      /* overlapping tail block */
        jmp     .Lloop

.Lfin:
        test    %rbx, %rbx
        je      .Lret
        /* copy the n sorted elements back and release the buffer */
        xor     %ecx, %ecx
3:      mov     (%rsi,%rcx,8), %rdx
        mov     %rdx, (%rbx,%rcx,8)
        inc     %rcx
        cmp     %r12, %rcx
        jb      3b
        add     $288, %rsp

.Lret:
        pop     %r12
        pop     %rbx
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section        .note.GNU-stack,"",@progbits
