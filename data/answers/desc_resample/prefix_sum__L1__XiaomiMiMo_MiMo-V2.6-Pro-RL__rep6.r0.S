/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 *   out[i] = a[0] + a[1] + ... + a[i]      (i = 0 .. n-1)
 *
 * x86-64 (System V ABI), GNU assembler, AT&T syntax.
 * SIMD: AVX2 (4 x 64-bit lanes).  No calls.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        mov     %rdi, %r8               /* r8  = n              */
        and     $7, %rdi                /* rdi = n % 8 (tail)   */
        shr     $3, %r8                 /* r8  = n / 8 (blocks) */

        vpxor   %xmm15, %xmm15, %xmm15  /* zero vector          */
        vpxor   %xmm13, %xmm13, %xmm13  /* carry = 0 (broadcast) */

        test    %r8, %r8
        jz      .Ltail

        .p2align 4
.Lvec_loop:
        vmovdqu (%rsi), %ymm0           /* x0 = a[i..i+3]   */
        vmovdqu 32(%rsi), %ymm1         /* x1 = a[i+4..i+7] */
        add     $64, %rsi

        /*
         * p = inclusive scan of a 4-lane vector (in ymm2):
         *    p = x + shift1(x) + shift2(x + shift1(x))
         * shift1: [0,x0,x1,x2]   (vpermq + vpblendd with zero)
         * shift2: [0,0,*,*]      (vperm2i128 with zero-blend)
         */
        vpermq      $0x93, %ymm0, %ymm4         /* [x3,x0,x1,x2]  */
        vpblendd    $0x03, %ymm15, %ymm4, %ymm4 /* [ 0,x0,x1,x2]  */
        vpaddq      %ymm0, %ymm4, %ymm2
        vperm2i128  $0x08, %ymm2, %ymm2, %ymm4
        vpaddq      %ymm2, %ymm4, %ymm2         /* p0 */

        vpermq      $0x93, %ymm1, %ymm4
        vpblendd    $0x03, %ymm15, %ymm4, %ymm4
        vpaddq      %ymm1, %ymm4, %ymm3
        vperm2i128  $0x08, %ymm3, %ymm3, %ymm4
        vpaddq      %ymm3, %ymm4, %ymm3         /* p1 */

        /* offset for the second half: carry + sum(x0) */
        vpermq      $0xFF, %ymm2, %ymm6         /* broadcast sum(x0) */
        vpaddq      %ymm13, %ymm6, %ymm7

        /* out[i..i+7] */
        vpaddq      %ymm13, %ymm2, %ymm2
        vmovdqu     %ymm2, (%rdx)
        vpaddq      %ymm7, %ymm3, %ymm5
        vmovdqu     %ymm5, 32(%rdx)
        add         $64, %rdx

        /* new carry = carry + sum of all 8 elements */
        vpaddq      %ymm1, %ymm0, %ymm4         /* u = x0+x1            */
        vpermq      $0x4E, %ymm4, %ymm5         /* swap 64-bit pairs    */
        vpaddq      %ymm5, %ymm4, %ymm4         /* [A,B,A,B]            */
        vpshufd     $0x4E, %ymm4, %ymm5         /* [B,A,B,A]            */
        vpaddq      %ymm5, %ymm4, %ymm4         /* broadcast of total   */
        vpaddq      %ymm4, %ymm13, %ymm13       /* carry += total       */

        dec         %r8
        jnz         .Lvec_loop

.Ltail:
        /* rdi = remaining 0..7 elements, rsi/rdx point past the vector part */
        vmovq       %xmm13, %rax                /* scalar running sum */

        .p2align 4
.Ltail_loop:
        test        %rdi, %rdi
        jz          .Ldone
        addq        (%rsi), %rax
        movq        %rax, (%rdx)
        add         $8, %rsi
        add         $8, %rdx
        dec         %rdi
        jmp         .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
