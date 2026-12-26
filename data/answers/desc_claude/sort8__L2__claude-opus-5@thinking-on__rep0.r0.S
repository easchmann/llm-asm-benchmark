/* sort8: sort each consecutive block of 8 longs in place.
 * void sort8(long n, long *a);   rdi = n, rsi = a
 * call-id: 993277
 */
        .text
        .globl  sort8
        .type   sort8, @function

/* ---- 4x4 transpose of 64-bit elements -------------------------------
 * outputs o0..o3 = transpose of inputs i0..i3
 * temps: ymm8, ymm9, ymm14, ymm15
 */
        .macro  T4 i0,i1,i2,i3,o0,o1,o2,o3
        vpunpcklqdq %ymm\i1, %ymm\i0, %ymm14
        vpunpckhqdq %ymm\i1, %ymm\i0, %ymm15
        vpunpcklqdq %ymm\i3, %ymm\i2, %ymm8
        vpunpckhqdq %ymm\i3, %ymm\i2, %ymm9
        vperm2i128  $0x20, %ymm8,  %ymm14, %ymm\o0
        vperm2i128  $0x20, %ymm9,  %ymm15, %ymm\o1
        vperm2i128  $0x31, %ymm8,  %ymm14, %ymm\o2
        vperm2i128  $0x31, %ymm9,  %ymm15, %ymm\o3
        .endm

/* ---- compare-exchange: ymm\a <- min(a,b), ymm\b <- max(a,b) ---------
 * signed 64-bit, temps ymm8/ymm9
 */
        .macro  CX a,b
        vpcmpgtq  %ymm\b, %ymm\a, %ymm8         /* mask = (a > b)      */
        vpblendvb %ymm8, %ymm\a, %ymm\b, %ymm9  /* tmp = mask ? a : b  */
        vpblendvb %ymm8, %ymm\b, %ymm\a, %ymm\a /* a   = mask ? b : a  */
        vmovdqa   %ymm9, %ymm\b
        .endm

sort8:
        mov     %rdi, %r9
        shr     $3, %r9                 /* r9 = number of groups        */
        mov     %r9, %r8
        shr     $2, %r8                 /* r8 = blocks of 4 groups      */
        and     $3, %r9                 /* r9 = leftover groups (0..3)  */
        mov     %rsi, %rdx              /* rdx = running pointer        */
        test    %r8, %r8
        je      .Ltail

        .p2align 4
.Lblock:
        /* ---- load elements 0..3 of the four groups and transpose ---- */
        vmovdqu   0(%rdx), %ymm10       /* g0: a[0..3]  */
        vmovdqu  64(%rdx), %ymm11       /* g1: a[0..3]  */
        vmovdqu 128(%rdx), %ymm12       /* g2: a[0..3]  */
        vmovdqu 192(%rdx), %ymm13       /* g3: a[0..3]  */
        T4      10,11,12,13,0,1,2,3     /* ymm0..3 = elements 0..3      */

        /* ---- load elements 4..7 of the four groups and transpose ---- */
        vmovdqu  32(%rdx), %ymm10
        vmovdqu  96(%rdx), %ymm11
        vmovdqu 160(%rdx), %ymm12
        vmovdqu 224(%rdx), %ymm13
        T4      10,11,12,13,4,5,6,7     /* ymm4..7 = elements 4..7      */

        /* ---- Batcher odd-even merge sort, 8 inputs, 19 comparators -- */
        CX      0,1
        CX      2,3
        CX      4,5
        CX      6,7

        CX      0,2
        CX      1,3
        CX      4,6
        CX      5,7

        CX      1,2
        CX      5,6

        CX      0,4
        CX      2,6
        CX      1,5
        CX      3,7

        CX      2,4
        CX      3,5

        CX      1,2
        CX      3,4
        CX      5,6

        /* ---- transpose back and store ------------------------------- */
        T4      0,1,2,3,10,11,12,13
        vmovdqu %ymm10,   0(%rdx)
        vmovdqu %ymm11,  64(%rdx)
        vmovdqu %ymm12, 128(%rdx)
        vmovdqu %ymm13, 192(%rdx)

        T4      4,5,6,7,10,11,12,13
        vmovdqu %ymm10,  32(%rdx)
        vmovdqu %ymm11,  96(%rdx)
        vmovdqu %ymm12, 160(%rdx)
        vmovdqu %ymm13, 224(%rdx)

        add     $256, %rdx
        dec     %r8
        jne     .Lblock

.Ltail:
        test    %r9, %r9
        je      .Ldone

        /* ---- scalar insertion sort for the remaining 1..3 groups ---- */
        .p2align 4
.Ltailgroup:
        mov     $1, %rcx                /* i = 1 */
.Lins_i:
        mov     (%rdx,%rcx,8), %rax     /* key = a[i] */
        mov     %rcx, %r10              /* j = i     */
.Lins_j:
        mov     -8(%rdx,%r10,8), %r11   /* a[j-1]    */
        cmp     %rax, %r11
        jle     .Lins_place
        mov     %r11, (%rdx,%r10,8)     /* a[j] = a[j-1] */
        dec     %r10
        jne     .Lins_j
.Lins_place:
        mov     %rax, (%rdx,%r10,8)
        inc     %rcx
        cmp     $8, %rcx
        jne     .Lins_i

        add     $64, %rdx
        dec     %r9
        jne     .Ltailgroup

.Ldone:
        vzeroupper
        ret
        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
