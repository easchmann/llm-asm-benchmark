/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Strategy: AVX2, 8 longs (two ymm vectors) per iteration.
 *   - compute the in-register prefix sum of each 4-lane vector
 *   - fold vector0's total into vector1
 *   - broadcast the 8-element block total *before* adding the carry-in,
 *     so the loop-carried dependency is a single vpaddq (1 cycle / 8 elems)
 *   - scalar cleanup for the remaining < 8 elements
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        movq    %rdi, %rcx              /* rcx = remaining count */
        vpxor   %xmm3, %xmm3, %xmm3     /* ymm3 = 0 (blend source)     */
        vpxor   %xmm4, %xmm4, %xmm4     /* ymm4 = running sum, broadcast */

        cmpq    $8, %rcx
        jl      .Ltail_check

        .p2align 4
.Lloop8:
        vmovdqu (%rsi), %ymm0           /* a[0..3] */
        vmovdqu 32(%rsi), %ymm1         /* a[4..7] */

        /* ---- local prefix sum of ymm0 ---- */
        vpermq  $0x90, %ymm0, %ymm2     /* [x0,x0,x1,x2]        */
        vpblendd $0x03, %ymm3, %ymm2, %ymm2  /* [0 ,x0,x1,x2]   */
        vpaddq  %ymm2, %ymm0, %ymm0     /* shift-1 add          */
        vperm2i128 $0x08, %ymm0, %ymm0, %ymm2 /* [0,0,y0,y1]    */
        vpaddq  %ymm2, %ymm0, %ymm0     /* shift-2 add -> prefix*/

        /* ---- local prefix sum of ymm1 ---- */
        vpermq  $0x90, %ymm1, %ymm2
        vpblendd $0x03, %ymm3, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1
        vperm2i128 $0x08, %ymm1, %ymm1, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1

        /* ---- fold total of first vector into second ---- */
        vpermq  $0xff, %ymm0, %ymm2     /* broadcast ymm0[3]    */
        vpaddq  %ymm2, %ymm1, %ymm1

        /* ---- block total (independent of carry-in) ---- */
        vpermq  $0xff, %ymm1, %ymm2     /* broadcast block sum  */

        /* ---- apply carry-in and store ---- */
        vpaddq  %ymm4, %ymm0, %ymm0
        vpaddq  %ymm4, %ymm1, %ymm1
        vpaddq  %ymm2, %ymm4, %ymm4     /* loop-carried: 1 add  */
        vmovdqu %ymm0, (%rdx)
        vmovdqu %ymm1, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jge     .Lloop8

.Ltail_check:
        vmovq   %xmm4, %rax             /* rax = running scalar sum */
        testq   %rcx, %rcx
        jle     .Ldone

        .p2align 4
.Ltail:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum
        .section .note.GNU-stack,"",@progbits
