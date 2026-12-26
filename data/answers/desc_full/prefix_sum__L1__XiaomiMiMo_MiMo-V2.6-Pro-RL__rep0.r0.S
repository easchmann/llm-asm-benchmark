/* ------------------------------------------------------------------
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *  out[i] = a[0] + a[1] + ... + a[i]      (i = 0 .. n-1)
 *
 *  System V AMD64 calling convention:
 *      %rdi = n, %rsi = a, %rdx = out
 *
 *  AVX2 implementation:
 *    - 4 x 4 int64 elements (128 bytes) per main-loop iteration,
 *    - vector blocks of 4 elements in the tail,
 *    - scalar loop for the last 0..3 elements.
 *
 *  %ymm12 holds the running total, replicated in all four 64-bit lanes.
 * ------------------------------------------------------------------ */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 5
prefix_sum:
        /* running total = 0 (in all lanes) */
        vpxor           %ymm12, %ymm12, %ymm12

        movq            %rdi, %r8
        andq            $15, %r8            /* r8 = n & 15  (tail length)   */
        movq            %rdi, %rcx
        shrq            $4, %rcx            /* rcx = n >> 4 (16-elem blocks)*/
        je              .Ltail

        .p2align 5
.Lloop16:
        /* ---- load 16 elements ---------------------------------- */
        vmovdqu         0(%rsi), %ymm0
        vmovdqu         32(%rsi), %ymm1
        vmovdqu         64(%rsi), %ymm2
        vmovdqu         96(%rsi), %ymm3

        /* ---- inclusive scan of 4 qwords inside each vector ----- */
        /* vec0 */
        vpslldq         $8, %ymm0, %ymm13      /* [0,a,0,c]                */
        vpaddq          %ymm13, %ymm0, %ymm0   /* [a,a+b,c,c+d]            */
        vpermq          $0x55, %ymm0, %ymm13   /* broadcast element 1      */
        vperm2i128      $0x08, %ymm13, %ymm13, %ymm13   /* zero low 128   */
        vpaddq          %ymm13, %ymm0, %ymm0   /* full scan of 4 elements  */

        /* vec1 */
        vpslldq         $8, %ymm1, %ymm13
        vpaddq          %ymm13, %ymm1, %ymm1
        vpermq          $0x55, %ymm1, %ymm13
        vperm2i128      $0x08, %ymm13, %ymm13, %ymm13
        vpaddq          %ymm13, %ymm1, %ymm1

        /* vec2 */
        vpslldq         $8, %ymm2, %ymm13
        vpaddq          %ymm13, %ymm2, %ymm2
        vpermq          $0x55, %ymm2, %ymm13
        vperm2i128      $0x08, %ymm13, %ymm13, %ymm13
        vpaddq          %ymm13, %ymm2, %ymm2

        /* vec3 */
        vpslldq         $8, %ymm3, %ymm13
        vpaddq          %ymm13, %ymm3, %ymm3
        vpermq          $0x55, %ymm3, %ymm13
        vperm2i128      $0x08, %ymm13, %ymm13, %ymm13
        vpaddq          %ymm13, %ymm3, %ymm3

        /* ---- propagate the running total over the 16 elements -- */
        vpaddq          %ymm12, %ymm0, %ymm0
        vpermq          $0xFF, %ymm0, %ymm13   /* total of elements 0..3   */
        vpaddq          %ymm13, %ymm1, %ymm1
        vpermq          $0xFF, %ymm1, %ymm13   /* total of elements 0..7   */
        vpaddq          %ymm13, %ymm2, %ymm2
        vpermq          $0xFF, %ymm2, %ymm13   /* total of elements 0..11  */
        vpaddq          %ymm13, %ymm3, %ymm3
        vpermq          $0xFF, %ymm3, %ymm12   /* new running total        */

        /* ---- store results ------------------------------------- */
        vmovdqu         %ymm0, 0(%rdx)
        vmovdqu         %ymm1, 32(%rdx)
        vmovdqu         %ymm2, 64(%rdx)
        vmovdqu         %ymm3, 96(%rdx)

        addq            $128, %rsi
        addq            $128, %rdx
        decq            %rcx
        jne             .Lloop16

        /* ---- tail: full vectors of 4 elements ------------------ */
.Ltail:
        cmpq            $4, %r8
        jb              .Lscalar

        .p2align 5
.Lloop4:
        vmovdqu         (%rsi), %ymm0

        vpslldq         $8, %ymm0, %ymm13
        vpaddq          %ymm13, %ymm0, %ymm0
        vpermq          $0x55, %ymm0, %ymm13
        vperm2i128      $0x08, %ymm13, %ymm13, %ymm13
        vpaddq          %ymm13, %ymm0, %ymm0

        vpaddq          %ymm12, %ymm0, %ymm0
        vpermq          $0xFF, %ymm0, %ymm12
        vmovdqu         %ymm0, (%rdx)

        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %r8
        cmpq            $4, %r8
        jae             .Lloop4

        /* ---- tail: last 0..3 elements, scalar ----------------- */
.Lscalar:
        testq           %r8, %r8
        je              .Ldone
        vmovq           %xmm12, %r9             /* running total as scalar */

.Lscalar_loop:
        movq            (%rsi), %r10
        addq            $8, %rsi
        addq            %r10, %r9
        movq            %r9, (%rdx)
        addq            $8, %rdx
        decq            %r8
        jne             .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
