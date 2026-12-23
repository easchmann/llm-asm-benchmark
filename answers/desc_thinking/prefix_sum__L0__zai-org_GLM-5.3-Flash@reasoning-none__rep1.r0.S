# =============================================================================
#  void prefix_sum(long n, const long *a, long *out)
#
#  Computes out[i] = a[0] + a[1] + ... + a[i]   for i = 0 .. n-1.
#
#  Calling convention: System V x86-64 (Linux)
#      rdi = n        rsi = a        rdx = out
#
#  Instruction set: SSE2 / AVX / AVX2 only (no AVX-512).
#  No function calls, no stack frame, no callee-saved registers touched.
# =============================================================================

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4

prefix_sum:
        /* ----------------------------------------------------------------
         * Scalar head loop: run the serial recurrence until the address
         * (out + 8*i) is 32-byte aligned, so the vector loop below does
         * not split cache lines.  At most 3 iterations.
         * ---------------------------------------------------------------- */
        movq    %rdx, %r9
        negq    %r9                     /* r9 = -out                       */
        shrq    $3, %r9                 /* r9 = (-out) / 8                 */
        andq    $3, %r9                 /* elements until out+8i 32B align */
        cmpq    %r9, %rdi
        cmovbq  %rdi, %r9               /* r9 = min(r9, n)                 */
        xorl    %eax, %eax              /* i = 0                           */
        xorl    %r8d, %r8d              /* s = 0                           */

.Lhead:
        cmpq    %r9, %rax
        jae     .Lhead_done
        addq    (%rsi,%rax,8), %r8      /* s += a[i]                       */
        movq    %r8, (%rdx,%rax,8)      /* out[i] = s                      */
        incq    %rax
        jmp     .Lhead

.Lhead_done:
        /* ----------------------------------------------------------------
         * Vector main loop: 8 elements (2 x AVX2 4-qword vectors) per
         * iteration.  Loop end index:
         *     r11 = i + 8 * floor((n - i) / 8)
         * ---------------------------------------------------------------- */
        movq    %rdi, %r11
        subq    %rax, %r11              /* r11 = n - i                     */
        andq    $-8, %r11
        addq    %rax, %r11              /* first index left for the tail   */

        vmovq   %r8, %xmm6              /* carry (prefix before vector part) */
        vpbroadcastq %xmm6, %ymm6       /* ymm6 = broadcast carry          */

        cmpq    %r11, %rax
        jae     .Lvec_done

        .p2align 4
.Lvec:
        vmovdqu  (%rsi,%rax,8),  %ymm0   /* x = a[i   .. i+3]              */
        vmovdqu 32(%rsi,%rax,8), %ymm1   /* y = a[i+4 .. i+7]              */

        /* inclusive scan of x  ->  ymm2 = [x0, x0+x1, x0+x1+x2, x0+..+x3]  */
        vpermq   $0x90, %ymm0, %ymm3    /* [x0, x0, x1, x2]               */
        vpaddq   %ymm3, %ymm0, %ymm2    /* [2x0, x0+x1, x1+x2, x2+x3]     */
        vpblendd $0x03, %ymm0, %ymm2, %ymm2  /* fix lane 0: p=[x0,x0+x1,x1+x2,x2+x3] */
        vpermq   $0x40, %ymm2, %ymm3    /* [p0, p0, p0, p1]               */
        vpaddq   %ymm3, %ymm2, %ymm4    /* lanes 2,3 now final            */
        vpblendd $0xF0, %ymm4, %ymm2, %ymm2  /* keep lanes 0,1 of p       */

        /* inclusive scan of y (same sequence) -> ymm4                      */
        vpermq   $0x90, %ymm1, %ymm3
        vpaddq   %ymm3, %ymm1, %ymm4
        vpblendd $0x03, %ymm1, %ymm4, %ymm4
        vpermq   $0x40, %ymm4, %ymm3
        vpaddq   %ymm3, %ymm4, %ymm5
        vpblendd $0xF0, %ymm5, %ymm4, %ymm4

        /* add incoming carry, store both blocks, update the carry         */
        vpaddq   %ymm6, %ymm2, %ymm2    /* out[i .. i+3]                  */
        vmovdqu  %ymm2, (%rdx,%rax,8)
        vpermq   $0xFF, %ymm2, %ymm6    /* broadcast out[i+3]             */
        vpaddq   %ymm6, %ymm4, %ymm1    /* out[i+4 .. i+7]                */
        vmovdqu  %ymm1, 32(%rdx,%rax,8)
        vpermq   $0xFF, %ymm1, %ymm6    /* broadcast out[i+7]: new carry  */

        addq     $8, %rax
        cmpq     %r11, %rax
        jb       .Lvec

.Lvec_done:
        /* carry back into scalar form.  Also correct when the vector loop
         * did not execute: then ymm6 still broadcasts the head's sum.      */
        vmovq    %xmm6, %r8

        /* ----------------------------------------------------------------
         * Scalar tail loop: remaining 0..7 elements.
         * ---------------------------------------------------------------- */
.Ltail:
        cmpq    %rdi, %rax
        jae     .Ltail_done
        addq    (%rsi,%rax,8), %r8      /* s += a[i]                       */
        movq    %r8, (%rdx,%rax,8)      /* out[i] = s                      */
        incq    %rax
        jmp     .Ltail

.Ltail_done:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
