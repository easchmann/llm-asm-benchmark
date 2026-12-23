/* void prefix_sum(long n, const long *a, long *out);
 *
 * System V x86-64: rdi = n, rsi = a, rdx = out
 * out[i] = a[0] + ... + a[i]     (n >= 1)
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* ymm2 = zero (lane fill), ymm3 = running carry (all lanes equal),
         * ymm0/ymm1 = data blocks, ymm4/ymm5/ymm6 = scratch            */
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx
        shrq    $3, %rcx                    /* 8 elements per iteration  */
        je      .Ltail

        .p2align 4
.Lloop:
        vmovdqu (%rsi), %ymm0               /* A = a[i..i+3]            */
        vmovdqu 32(%rsi), %ymm1             /* B = a[i+4..i+7]          */

        /* ---- inclusive scan inside A (4 x 64 bit lanes) ---- */
        vpermq   $0x93, %ymm0, %ymm4        /* [x, A0, A1, A2]          */
        vpblendd $0x03, %ymm2, %ymm4, %ymm4 /* [0, A0, A1, A2]          */
        vpaddq   %ymm4, %ymm0, %ymm0        /* [A0, A0+A1, A1+A2, A2+A3]*/
        vpermq   $0x40, %ymm0, %ymm4        /* [A0, A0, A0, A0+A1]      */
        vpblendd $0x0F, %ymm2, %ymm4, %ymm4 /* [0, 0, A0, A0+A1]        */
        vpaddq   %ymm4, %ymm0, %ymm0        /* = prefix sums of A       */

        /* ---- inclusive scan inside B ---- */
        vpermq   $0x93, %ymm1, %ymm5
        vpblendd $0x03, %ymm2, %ymm5, %ymm5
        vpaddq   %ymm5, %ymm1, %ymm1
        vpermq   $0x40, %ymm1, %ymm5
        vpblendd $0x0F, %ymm2, %ymm5, %ymm5
        vpaddq   %ymm5, %ymm1, %ymm1

        /* ---- chain the blocks together with the carry ---- */
        vpermq   $0xFF, %ymm0, %ymm4        /* total of A (broadcast)   */
        vpaddq   %ymm3, %ymm0, %ymm0        /* A += carry               */
        vpaddq   %ymm4, %ymm3, %ymm6        /* carry + total(A)         */
        vmovdqu  %ymm0, (%rdx)              /* out[i..i+3]              */

        vpermq   $0xFF, %ymm1, %ymm5        /* total of B (broadcast)   */
        vpaddq   %ymm6, %ymm1, %ymm1        /* B += carry + total(A)    */
        vmovdqu  %ymm1, 32(%rdx)            /* out[i+4..i+7]            */
        vpaddq   %ymm5, %ymm6, %ymm3        /* new carry, all lanes     */

        addq     $64, %rsi
        addq     $64, %rdx
        decq     %rcx
        jnz      .Lloop

.Ltail:
        movq    %rdi, %rcx
        andq    $7, %rcx                    /* leftover elements        */
        vmovq   %xmm3, %rax                 /* scalar running sum       */
        testq   %rcx, %rcx
        je      .Ldone
.Ltailloop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ltailloop
.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
