/*
 *  void prefix_sum(long n, const long *a, long *out);
 *
 *  Inclusive prefix sums of 64-bit signed values:
 *
 *      out[i] = a[0] + a[1] + ... + a[i],   i = 0 ... n-1
 *
 *  x86-64 System V ABI, GNU assembler (AT&T syntax), AVX2 (no AVX-512).
 *  No other function is called.  Nothing is assumed about n other than
 *  the fact that it is a runtime value (n >= 1).
 *
 *  Algorithm
 *  ---------
 *  16 elements (four 256-bit vectors of 4 longs) are consumed at a time.
 *  Every vector is scanned independently with
 *
 *      vpslldq    $8                   -> [0,  x0,      0,  x2]
 *      vpaddq                         -> [x0, x0+x1,   x2, x2+x3]
 *      vpermq     $0x50               -> [x0, x0,  x0+x1, x0+x1]
 *      vperm2i128 $0x18               -> [0,  0,  x0+x1, x0+x1]   (low half zeroed)
 *      vpaddq                         -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *
 *  The group totals are broadcast with vpermq $0xFF and merged into a
 *  running-total register (ymm15, all four lanes always equal).  This
 *  keeps the only serial dependency (the running total) at one vector add
 *  per 4 elements while all of the scan work is completely independent.
 *
 *  Any remainder (0 ... 15 elements) is executed in a scalar loop.
 *
 *  Register use: %rdi = n (countdown), %rsi = a, %rdx = out,
 *                %rax = scalar sum, ymm15 = broadcast running sum,
 *                ymm0..ymm3 = scanned groups, ymm4..ymm6 = group totals,
 *                ymm7 = scratch.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

        .p2align 4
prefix_sum:
        vpxor   %ymm15, %ymm15, %ymm15          /* C = 0 (broadcast) */

        cmpq    $16, %rdi
        jb      .Ltail

        .p2align 4
.Lloop16:
        /* ---- load 16 input elements ---- */
        vmovdqu         0(%rsi), %ymm0
        vmovdqu        32(%rsi), %ymm1
        vmovdqu        64(%rsi), %ymm2
        vmovdqu        96(%rsi), %ymm3

        /* ---- inclusive scan of group 0 (ymm0) ---- */
        vpslldq         $8, %ymm0, %ymm7
        vpaddq          %ymm7, %ymm0, %ymm0
        vpermq          $0x50, %ymm0, %ymm7
        vperm2i128      $0x18, %ymm7, %ymm7, %ymm7
        vpaddq          %ymm7, %ymm0, %ymm0

        /* ---- inclusive scan of group 1 (ymm1) ---- */
        vpslldq         $8, %ymm1, %ymm7
        vpaddq          %ymm7, %ymm1, %ymm1
        vpermq          $0x50, %ymm1, %ymm7
        vperm2i128      $0x18, %ymm7, %ymm7, %ymm7
        vpaddq          %ymm7, %ymm1, %ymm1

        /* ---- inclusive scan of group 2 (ymm2) ---- */
        vpslldq         $8, %ymm2, %ymm7
        vpaddq          %ymm7, %ymm2, %ymm2
        vpermq          $0x50, %ymm2, %ymm7
        vperm2i128      $0x18, %ymm7, %ymm7, %ymm7
        vpaddq          %ymm7, %ymm2, %ymm2

        /* ---- inclusive scan of group 3 (ymm3) ---- */
        vpslldq         $8, %ymm3, %ymm7
        vpaddq          %ymm7, %ymm3, %ymm3
        vpermq          $0x50, %ymm3, %ymm7
        vperm2i128      $0x18, %ymm7, %ymm7, %ymm7
        vpaddq          %ymm7, %ymm3, %ymm3

        /* ---- broadcast totals of groups 0..2 ---- */
        vpermq          $0xFF, %ymm0, %ymm4
        vpermq          $0xFF, %ymm1, %ymm5
        vpermq          $0xFF, %ymm2, %ymm6

        /* ---- offset each group with the running total and store ---- */
        vpaddq          %ymm15, %ymm0, %ymm0
        vmovdqu         %ymm0,  0(%rdx)
        vpaddq          %ymm4, %ymm15, %ymm15   /* C += total(group 0) */

        vpaddq          %ymm15, %ymm1, %ymm1
        vmovdqu         %ymm1, 32(%rdx)
        vpaddq          %ymm5, %ymm15, %ymm15   /* C += total(group 1) */

        vpaddq          %ymm15, %ymm2, %ymm2
        vmovdqu         %ymm2, 64(%rdx)
        vpaddq          %ymm6, %ymm15, %ymm15   /* C += total(group 2) */

        vpaddq          %ymm15, %ymm3, %ymm3
        vmovdqu         %ymm3, 96(%rdx)
        vpermq          $0xFF, %ymm3, %ymm15    /* C = running total so far */

        addq            $128, %rsi
        addq            $128, %rdx
        subq            $16, %rdi
        cmpq            $16, %rdi
        jae             .Lloop16

/* ---- remainder: 0 ... 15 elements, handled scalar ---- */
.Ltail:
        testq           %rdi, %rdi
        je              .Ldone
        vmovq           %xmm15, %rax            /* scalar running total */
.Ltail_loop:
        addq            (%rsi), %rax
        movq            %rax, (%rdx)
        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rdi
        jnz             .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section        .note.GNU-stack,"",@progbits
