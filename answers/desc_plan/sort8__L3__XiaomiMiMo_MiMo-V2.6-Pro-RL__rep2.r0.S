/*
 *  void sort8(long n, long *a);
 *
 *  Sort each consecutive group of 8 signed 64-bit elements of `a`
 *  into ascending order, in place.
 *
 *  x86-64 Linux, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *      %rdi = n      (first integer argument)
 *      %rsi = a      (second integer argument)
 *  void return: no value, fall through to `ret`.
 *
 *  Uses only SSE2-free VEX-encoded AVX / AVX2 256-bit instructions.
 *  No AVX-512, no calls, no stack frame, no callee-saved registers.
 */

        .text
        .globl  sort8
        .type   sort8, @function
sort8:
        testq   %rdi, %rdi
        jle     .Lexit                 /* n <= 0 : nothing to do */

        movq    %rdi, %r8
        andq    $7, %r8                /* r  = n & 7   (tail element count) */
        andq    $-8, %rdi              /* n8 = n & ~7  (elements in whole groups) */
        leaq    (%rsi,%rdi,8), %rdx    /* end8 = a + 8*n8 (byte address) */
        movq    %rsi, %rdi             /* cur = a (group pointer) */
        cmpq    %rdx, %rdi
        jae     .Ltail                 /* no complete group at all */

        .p2align 4
.Lgroup:
        /* -------- load the 8-element group ------------------------- */
        vmovdqu (%rdi), %ymm0          /* lanes 0..3  = a[0..3] */
        vmovdqu 32(%rdi), %ymm1        /* lanes 0..3  = a[4..7] */

        /* -------- sort each half of 4 with a 4-input network --------
         * stages: (0,1)&(2,3) ; (0,2)&(1,3) ; (1,2)
         * min/max are built with vpcmpgtq + vpblendvb (signed 64-bit),
         * positions are restored with vblendpd.
         */

        /* --- ymm0 : stage (0,1)&(2,3) : partner lanes [1,0,3,2] --- */
        vpermpd   $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3            /* mask = (x > p) */
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4     /* min  = p ? p : x */
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2     /* max  = p ? x : p */
        vblendpd  $0x0A, %ymm2, %ymm4, %ymm0     /* lanes 0,2=min; 1,3=max */

        /* --- ymm0 : stage (0,2)&(1,3) : partner lanes [2,3,0,1] --- */
        vpermpd   $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2
        vblendpd  $0x0C, %ymm2, %ymm4, %ymm0     /* lanes 0,1=min; 2,3=max */

        /* --- ymm0 : stage (1,2) : partner lanes [0,2,1,3] --------- */
        vpermpd   $0xD8, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2
        vblendpd  $0x04, %ymm2, %ymm4, %ymm0     /* lane 2=max; 0,1,3=min */

        /* --- ymm1 : the same three rounds on elements 4..7 -------- */
        vpermpd   $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm2
        vblendpd  $0x0A, %ymm2, %ymm4, %ymm1

        vpermpd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm2
        vblendpd  $0x0C, %ymm2, %ymm4, %ymm1

        vpermpd   $0xD8, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm2
        vblendpd  $0x04, %ymm2, %ymm4, %ymm1

        /* -------- bitonic merge of the two sorted halves ----------
         * ymm0 = a0<=a1<=a2<=a3 , ymm1 = b0<=b1<=b2<=b3
         */
        vpermpd   $0x1B, %ymm1, %ymm1             /* ymm1 = [b3,b2,b1,b0] */
        vpcmpgtq  %ymm1, %ymm0, %ymm3             /* mask = (ymm0 > ymm1) */
        vpblendvb %ymm3, %ymm1, %ymm0, %ymm4      /* lane-wise min        */
        vpblendvb %ymm3, %ymm0, %ymm1, %ymm1      /* lane-wise max        */
        vmovdqa   %ymm4, %ymm0

        /* --- half-cleaner of distance 2 (pairs 0-2, 1-3) ---------- */
        vpermpd   $0x4E, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2
        vblendpd  $0x0C, %ymm2, %ymm4, %ymm0

        vpermpd   $0x4E, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm2
        vblendpd  $0x0C, %ymm2, %ymm4, %ymm1

        /* --- half-cleaner of distance 1 (pairs 0-1, 2-3) ---------- */
        vpermpd   $0xB1, %ymm0, %ymm2
        vpcmpgtq  %ymm2, %ymm0, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm0, %ymm4
        vpblendvb %ymm3, %ymm0, %ymm2, %ymm2
        vblendpd  $0x0A, %ymm2, %ymm4, %ymm0

        vpermpd   $0xB1, %ymm1, %ymm2
        vpcmpgtq  %ymm2, %ymm1, %ymm3
        vpblendvb %ymm3, %ymm2, %ymm1, %ymm4
        vpblendvb %ymm3, %ymm1, %ymm2, %ymm2
        vblendpd  $0x0A, %ymm2, %ymm4, %ymm1

        /* -------- store the sorted group -------------------------- */
        vmovdqu %ymm0, (%rdi)          /* a[0..3] = four smallest, sorted */
        vmovdqu %ymm1, 32(%rdi)        /* a[4..7] = four largest,  sorted */

        addq    $64, %rdi              /* next group (8 * 8 bytes) */
        cmpq    %rdx, %rdi
        jb      .Lgroup

        /* -------- tail: r = n & 7 leftover elements ---------------
         * For a positive multiple of 8 this is always zero; the code is
         * a small scalar insertion sort for robustness.
         *   t = end8 = &a[n8]
         */
.Ltail:
        testq   %r8, %r8
        jz      .Lexit
        movq    $1, %r9                /* j = 1 */
.Lins_j:
        cmpq    %r8, %r9
        jae     .Lexit                 /* j >= r : done */
        movq    (%rdx,%r9,8), %rax     /* x = t[j] */
        movq    %r9, %r10
        decq    %r10                   /* i = j - 1 */
.Lins_i:
        testq   %r10, %r10
        js      .Lins_store            /* i < 0 */
        movq    (%rdx,%r10,8), %rcx    /* y = t[i] */
        cmpq    %rax, %rcx             /* flags = y - x */
        jle     .Lins_store            /* y <= x : stop shifting */
        movq    %rcx, 8(%rdx,%r10,8)   /* t[i+1] = y */
        decq    %r10
        jmp     .Lins_i
.Lins_store:
        incq    %r10                   /* i = i + 1 */
        movq    %rax, 8(%rdx,%r10,8)   /* t[i+1] = x */
        incq    %r9                    /* j++ */
        jmp     .Lins_j

.Lexit:
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
