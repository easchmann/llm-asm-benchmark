/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]
 *
 * System V AMD64 ABI:   n -> %rdi,  a -> %rsi,  out -> %rdx
 *
 * Algorithm
 *  ---------
 *  The algorithm is inherently serial in the carry (running total), so we
 *  keep the running total in *all* lanes of %ymm0 and add it to every
 *  element.  Each 8-element block is converted into a block-local inclusive
 *  scan with two shuffle/add steps ("Hillis-Steele" inside the register),
 *  i.e. with no dependency on the previous block, so those chains from
 *  consecutive iterations overlap.  Only the running total is a true
 *  loop-carried dependency (add + 1 shuffle per 8 elements).
 *
 *  Blocks of 8 elements:  AVX2 main loop.
 *  Tail (< 8 elements):   plain scalar loop.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        testq   %rdi, %rdi
        jle     .Ldone

        cmpq    $8, %rdi
        jae     .Lvec

        /* n < 8: everything is done by the scalar loop */
        xorl    %eax, %eax
        jmp     .Lscalar

.Lvec:
        movq    %rdi, %rcx
        andq    $7, %rdi                /* rdi = number of tail elements   */
        shrq    $3, %rcx                /* rcx = number of 8-element blocks*/

        vpxor   %ymm5, %ymm5, %ymm5     /* ymm5 = zero filler              */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = running total (broadcast)*/

        .p2align 4
.Lloop8:
        vmovdqu     (%rsi), %ymm1       /* a[i .. i+3]                     */
        vmovdqu     32(%rsi), %ymm2     /* a[i+4 .. i+7]                   */

        /* ---- local inclusive scan of ymm1 -------------------------
           ymm1 = [v0, v1, v2, v3]                                       */
        vpermq      $0x90, %ymm1, %ymm3         /* [v0, v0, v1, v2]      */
        vpblendq    $0x01, %ymm5, %ymm3, %ymm3  /* [ 0, v0, v1, v2]      */
        vpaddq      %ymm3, %ymm1, %ymm3         /* [v0, v0+v1, v1+v2,
                                                    v2+v3]                */
        vperm2i128  $0x02, %ymm5, %ymm3, %ymm4  /* [ 0, 0, t0, t1]       */
        vpaddq      %ymm4, %ymm3, %ymm3         /* plo = [v0, v0+v1,
                                                        v0+v1+v2,
                                                        v0+..+v3]        */

        /* ---- local inclusive scan of ymm2 ------------------------- */
        vpermq      $0x90, %ymm2, %ymm4
        vpblendq    $0x01, %ymm5, %ymm4, %ymm4
        vpaddq      %ymm4, %ymm2, %ymm4
        vperm2i128  $0x02, %ymm5, %ymm4, %ymm6
        vpaddq      %ymm6, %ymm4, %ymm4         /* phi = [v4, v4+v5,
                                                        v4+v5+v6,
                                                        v4+..+v7]        */

        /* carry the first half into the second half */
        vpermq      $0xFF, %ymm3, %ymm6         /* plo[3] in every lane  */
        vpaddq      %ymm6, %ymm4, %ymm4         /* block prefixes 4..7   */

        /* add the running total and store the results */
        vpaddq      %ymm0, %ymm3, %ymm6
        vmovdqu     %ymm6, (%rdx)
        vpaddq      %ymm0, %ymm4, %ymm6
        vmovdqu     %ymm6, 32(%rdx)

        /* new running total = last value stored, in every lane */
        vpermq      $0xFF, %ymm6, %ymm0

        addq        $64, %rsi
        addq        $64, %rdx
        decq        %rcx
        jnz         .Lloop8

        /* vector part finished */
        vmovq       %xmm0, %rax                 /* scalar running total  */
        vzeroupper

        testq       %rdi, %rdi
        jz          .Ldone
        /* fall through: rdi = tail count, rsi/rdx -> tail, rax = total */

        .p2align 4
.Lscalar:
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

        .section .note.GNU-stack,"",@progbits
