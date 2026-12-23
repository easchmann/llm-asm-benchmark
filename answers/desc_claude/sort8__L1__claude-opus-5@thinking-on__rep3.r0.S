/* call-id: 231116
 * void sort8(long n, long *a)
 *   n = number of elements (positive multiple of 8), a = array
 *   sorts each consecutive block of 8 longs into ascending order, in place.
 *
 * Strategy: handle 4 groups (32 longs) per iteration.
 *   - load the 4 groups as 8 ymm "rows" (2 rows per group)
 *   - two 4x4 transposes of 64-bit elements  =>  ymm_i holds a[8g+i] for g=0..3
 *   - 19-comparator sorting network on the 8 registers (signed 64-bit min/max)
 *   - transpose back, store
 * Remaining 0..3 groups: scalar insertion sort.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* ---- compare-exchange: (a,b) -> (min(a,b), max(a,b)), signed 64-bit ---- */
/* uses %ymm8 (mask) and %ymm9 (scratch) */
        .macro  CX a, b
        vpcmpgtq  \b, \a, %ymm8          /* mask = (a > b) */
        vpblendvb %ymm8, \a, \b, %ymm9   /* ymm9 = mask ? a : b  = max */
        vpblendvb %ymm8, \b, \a, \a      /* a    = mask ? b : a  = min */
        vmovdqa   %ymm9, \b              /* b    = max */
        .endm

/* ---- 4x4 transpose of 64-bit elements, in place over r0..r3 ---- */
/* uses %ymm10-%ymm13 as scratch */
        .macro  TR4 r0, r1, r2, r3
        vpunpcklqdq \r1, \r0, %ymm10     /* [r0.0,r1.0 | r0.2,r1.2] */
        vpunpckhqdq \r1, \r0, %ymm11     /* [r0.1,r1.1 | r0.3,r1.3] */
        vpunpcklqdq \r3, \r2, %ymm12     /* [r2.0,r3.0 | r2.2,r3.2] */
        vpunpckhqdq \r3, \r2, %ymm13     /* [r2.1,r3.1 | r2.3,r3.3] */
        vperm2i128  $0x20, %ymm12, %ymm10, \r0
        vperm2i128  $0x20, %ymm13, %ymm11, \r1
        vperm2i128  $0x31, %ymm12, %ymm10, \r2
        vperm2i128  $0x31, %ymm13, %ymm11, \r3
        .endm

sort8:
        mov     %rdi, %rax
        shr     $3, %rax                 /* rax = number of groups m */
        test    %rax, %rax
        jz      .Ldone

        cmp     $4, %rax
        jb      .Ltail

/* ============================ 4 groups at a time ======================= */
        .align  16
.Lloop4:
        /* --- load the four "low" halves and transpose -> slots 0..3 --- */
        vmovdqu    0(%rsi), %ymm0        /* group0 [0..3] */
        vmovdqu   64(%rsi), %ymm1        /* group1 [0..3] */
        vmovdqu  128(%rsi), %ymm2        /* group2 [0..3] */
        vmovdqu  192(%rsi), %ymm3        /* group3 [0..3] */
        TR4     %ymm0, %ymm1, %ymm2, %ymm3

        /* --- load the four "high" halves and transpose -> slots 4..7 --- */
        vmovdqu   32(%rsi), %ymm4        /* group0 [4..7] */
        vmovdqu   96(%rsi), %ymm5        /* group1 [4..7] */
        vmovdqu  160(%rsi), %ymm6        /* group2 [4..7] */
        vmovdqu  224(%rsi), %ymm7        /* group3 [4..7] */
        TR4     %ymm4, %ymm5, %ymm6, %ymm7

        /* ---------------- sorting network, 8 inputs, 19 CEs -------------
         * sort [0..3] and [4..7] (5 comparators each):
         *   (0,1)(2,3)(0,2)(1,3)(1,2)   and   (4,5)(6,7)(4,6)(5,7)(5,6)
         * odd-even merge of the two sorted halves (9 comparators):
         *   (0,4)(2,6)(1,5)(3,7) | (2,4)(3,5) | (1,2)(3,4)(5,6)
         */
        CX      %ymm0, %ymm1
        CX      %ymm2, %ymm3
        CX      %ymm4, %ymm5
        CX      %ymm6, %ymm7

        CX      %ymm0, %ymm2
        CX      %ymm1, %ymm3
        CX      %ymm4, %ymm6
        CX      %ymm5, %ymm7

        CX      %ymm1, %ymm2
        CX      %ymm5, %ymm6

        CX      %ymm0, %ymm4
        CX      %ymm2, %ymm6
        CX      %ymm1, %ymm5
        CX      %ymm3, %ymm7

        CX      %ymm2, %ymm4
        CX      %ymm3, %ymm5

        CX      %ymm1, %ymm2
        CX      %ymm3, %ymm4
        CX      %ymm5, %ymm6

        /* --- transpose back and store --- */
        TR4     %ymm0, %ymm1, %ymm2, %ymm3
        vmovdqu %ymm0,   0(%rsi)
        vmovdqu %ymm1,  64(%rsi)
        vmovdqu %ymm2, 128(%rsi)
        vmovdqu %ymm3, 192(%rsi)

        TR4     %ymm4, %ymm5, %ymm6, %ymm7
        vmovdqu %ymm4,  32(%rsi)
        vmovdqu %ymm5,  96(%rsi)
        vmovdqu %ymm6, 160(%rsi)
        vmovdqu %ymm7, 224(%rsi)

        add     $256, %rsi               /* 4 groups * 8 * 8 bytes */
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lloop4

        test    %rax, %rax
        jz      .Ldone

/* ================= leftover groups: scalar insertion sort ============== */
.Ltail:
        mov     %rsi, %rdx               /* rdx = current group base */
.Ltail_group:
        mov     $1, %rcx                 /* i = 1 */
.Lins_i:
        mov     (%rdx,%rcx,8), %r8       /* x = a[i] */
        mov     %rcx, %r9                /* r9 = j+1, starts at i */
.Lins_j:
        mov     -8(%rdx,%r9,8), %r10     /* a[j] */
        cmp     %r8, %r10
        jle     .Lins_place              /* a[j] <= x -> stop (signed) */
        mov     %r10, (%rdx,%r9,8)       /* a[j+1] = a[j] */
        dec     %r9
        jnz     .Lins_j
.Lins_place:
        mov     %r8, (%rdx,%r9,8)        /* a[j+1] = x */
        inc     %rcx
        cmp     $8, %rcx
        jb      .Lins_i

        add     $64, %rdx                /* next group */
        dec     %rax
        jnz     .Ltail_group

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
