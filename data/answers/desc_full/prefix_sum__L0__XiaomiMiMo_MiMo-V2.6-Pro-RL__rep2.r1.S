/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]
 *
 * System V AMD64 ABI:  n -> %rdi,  a -> %rsi,  out -> %rdx
 *
 * Algorithm
 *  ---------
 *  The only loop-carried dependency is the running total, so it is kept in
 *  all four lanes of %ymm0.  Each iteration processes 8 elements: both
 *  four-element halves are turned into a block-local inclusive scan in the
 *  register (two "Hillis-Steele" shuffle/mask/add steps), the total of the
 *  first half is folded into the second half, and finally the running total
 *  is added before storing.  Only the running-total chain (add + vpermq per
 *  8 elements) is carried across iterations.
 *
 *  AVX2 main loop: 8 longs per iteration.
 *  Tail / n < 8:   scalar loop.
 *
 * No blend instructions are needed: the shifted registers are produced with
 * vpermq and the lanes that must become zero are cleared with vpand against
 * two constants.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* %rdi = n, %rsi = a, %rdx = out */
        testq   %rdi, %rdi
        jle     .Ldone

        cmpq    $8, %rdi
        jb      .Lsmall                 /* n < 8: scalar only            */

        movq    %rdi, %rcx
        andq    $7, %rdi                /* %rdi = tail count             */
        shrq    $3, %rcx                /* %rcx = number of 8-blocks     */

        vmovdqu .Lmask1(%rip), %ymm8    /* [ 0,-1,-1,-1]  (qwords)       */
        vmovdqu .Lmask2(%rip), %ymm9    /* [ 0, 0,-1,-1]                */
        vpxor   %ymm0, %ymm0, %ymm0     /* running total, all lanes      */

        .p2align 4
.Lloop8:
        vmovdqu     (%rsi), %ymm1       /* [v0, v1, v2, v3]              */
        vmovdqu     32(%rsi), %ymm2     /* [v4, v5, v6, v7]              */

        /* ---- local inclusive scan of ymm1 -------------------------- */
        vpermq      $0x90, %ymm1, %ymm3         /* [v0, v0, v1, v2]      */
        vpand       %ymm8, %ymm3, %ymm3         /* [ 0, v0, v1, v2]      */
        vpaddq      %ymm3, %ymm1, %ymm1         /* [y0, y1, y2, y3]      */
        vpermq      $0x40, %ymm1, %ymm3         /* [y0, y0, y0, y1]      */
        vpand       %ymm9, %ymm3, %ymm3         /* [ 0, 0, y0, y1]       */
        vpaddq      %ymm3, %ymm1, %ymm1         /* [s0, s1, s2, s3]      */

        /* ---- local inclusive scan of ymm2 -------------------------- */
        vpermq      $0x90, %ymm2, %ymm3
        vpand       %ymm8, %ymm3, %ymm3
        vpaddq      %ymm3, %ymm2, %ymm2         /* [u0, u1, u2, u3]      */
        vpermq      $0x40, %ymm2, %ymm3
        vpand       %ymm9, %ymm3, %ymm3
        vpaddq      %ymm3, %ymm2, %ymm2         /* [t0, t1, t2, t3]      */

        /* carry the first half into the second half */
        vpermq      $0xFF, %ymm1, %ymm3         /* [s3, s3, s3, s3]      */
        vpaddq      %ymm3, %ymm2, %ymm2

        /* add the running total and store the results */
        vpaddq      %ymm0, %ymm1, %ymm3
        vmovdqu     %ymm3, (%rdx)
        vpaddq      %ymm0, %ymm2, %ymm3
        vmovdqu     %ymm3, 32(%rdx)

        /* new running total = last value stored, in every lane */
        vpermq      $0xFF, %ymm3, %ymm0

        addq        $64, %rsi
        addq        $64, %rdx
        decq        %rcx
        jnz         .Lloop8

        /* vector part finished: %rdi = tail count, %rsi/%rdx -> tail */
        vzeroupper
        movq        %xmm0, %rax             /* scalar running total      */
        testq       %rdi, %rdi
        jz          .Ldone
        jmp         .Lscalar_loop           /* %rax already holds total  */

        .p2align 4
.Lsmall:
        xorl        %eax, %eax
        /* fall through: %rdi = n, %rax = 0 */

        .p2align 4
.Lscalar_loop:
        addq        (%rsi), %rax
        movq        %rax, (%rdx)
        addq        $8, %rsi
        addq        $8, %rdx
        decq        %rdi
        jnz         .Lscalar_loop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .rodata
        .p2align 5
.Lmask1:
        .quad 0x0000000000000000
        .quad 0xFFFFFFFFFFFFFFFF
        .quad 0xFFFFFFFFFFFFFFFF
        .quad 0xFFFFFFFFFFFFFFFF
.Lmask2:
        .quad 0x0000000000000000
        .quad 0x0000000000000000
        .quad 0xFFFFFFFFFFFFFFFF
        .quad 0xFFFFFFFFFFFFFFFF

        .section .note.GNU-stack,"",@progbits
