/*
 * sort8(long n, long *a)
 *
 * For every group of 8 consecutive int64 elements a[8g .. 8g+7],
 * sort the 8 elements of that group ascending, in place.
 * System V AMD64, GNU as, AT&T syntax.  Requires AVX2 (no AVX-512).
 *
 * Registers:
 *   rdi  = n (kept untouched until the tail)
 *   rsi  = walking pointer, initially a
 *   rax  = end = a + 8*(n & ~7)   (byte address one past the last full group)
 *   ymm0 = low half  [x0 x1 x2 x3]
 *   ymm1 = high half [x4 x5 x6 x7]
 *   ymm2 = shuffled copy
 *   ymm3 = min result, ymm4 = max result, ymm5 = 64-bit compare mask
 *   rcx, rdx, r8, r9, rax = scalar tail (insertion sort of a contract-violating
 *                           remainder; n is a multiple of 8, so it is skipped)
 *
 * No callee-saved register is used, no stack frame, no calls.
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .align  16
sort8:
        testq   %rdi, %rdi
        jle     .Ldone                      /* n <= 0: nothing to do */

        movq    %rdi, %rax
        andq    $-8, %rax                   /* n & ~7  (full groups) */
        leaq    (%rsi, %rax, 8), %rax       /* end = a + 8*(n & ~7)   */

        .align  16
.Lloop:
        cmpq    %rax, %rsi
        je      .Ltail

        vmovdqu (%rsi), %ymm0               /* [x0 x1 x2 x3] */
        vmovdqu 32(%rsi), %ymm1             /* [x4 x5 x6 x7] */

        /* ---------- sort4(ymm0): (0,1)(2,3) ---------- */
        vpermq   $0xB1, %ymm0, %ymm2        /* [x1 x0 x3 x2] */
        vpcmpgtq %ymm2, %ymm0, %ymm5        /* ymm5 = (ymm0 > ymm2) */
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3   /* min */
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4   /* max */
        vpblendd $0xCC, %ymm4, %ymm3, %ymm0    /* lanes 1,3 from max */

        /* ---------- sort4(ymm0): (0,2)(1,3) ---------- */
        vpermq   $0x4E, %ymm0, %ymm2        /* [x2 x3 x0 x1] */
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0    /* lanes 2,3 from max */

        /* ---------- sort4(ymm0): (1,2) ---------- */
        vpermq   $0xD8, %ymm0, %ymm2        /* [x0 x2 x1 x3] */
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0x30, %ymm4, %ymm3, %ymm0    /* lane 2 from max */

        /* ---------- sort4(ymm1): (0,1)(2,3) ---------- */
        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xCC, %ymm4, %ymm3, %ymm1

        /* ---------- sort4(ymm1): (0,2)(1,3) ---------- */
        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm1

        /* ---------- sort4(ymm1): (1,2) ---------- */
        vpermq   $0xD8, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0x30, %ymm4, %ymm3, %ymm1

        /* high half descending  =>  [ymm0,ymm1] is bitonic */
        vpermq   $0x1B, %ymm1, %ymm1

        /* ---------- bitonic merge stage (i, i+4), i=0..3 ---------- */
        vpcmpgtq %ymm1, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm1, %ymm0, %ymm3   /* min */
        vpblendvb %ymm5, %ymm0, %ymm1, %ymm4   /* max */
        vmovdqa  %ymm3, %ymm0
        vmovdqa  %ymm4, %ymm1

        /* ---------- merge4(ymm0): (0,2)(1,3) ---------- */
        vpermq   $0x4E, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm0

        /* ---------- merge4(ymm0): (0,1)(2,3) ---------- */
        vpermq   $0xB1, %ymm0, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm0, %ymm3
        vpblendvb %ymm5, %ymm0, %ymm2, %ymm4
        vpblendd $0xCC, %ymm4, %ymm3, %ymm0

        /* ---------- merge4(ymm1): (0,2)(1,3) ---------- */
        vpermq   $0x4E, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xF0, %ymm4, %ymm3, %ymm1

        /* ---------- merge4(ymm1): (0,1)(2,3) ---------- */
        vpermq   $0xB1, %ymm1, %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm5
        vpblendvb %ymm5, %ymm2, %ymm1, %ymm3
        vpblendvb %ymm5, %ymm1, %ymm2, %ymm4
        vpblendd $0xCC, %ymm4, %ymm3, %ymm1

        vmovdqu %ymm0, (%rsi)
        vmovdqu %ymm1, 32(%rsi)
        addq    $64, %rsi
        jmp     .Lloop

/*
 * Scalar tail: insertion sort of the remaining r = n & 7 elements at rsi.
 * With the stated contract (n a multiple of 8) this is never reached with
 * r > 0; it only keeps the function total for out-of-contract inputs.
 */
.Ltail:
        movq    %rdi, %rcx
        andq    $7, %rcx                    /* r = n & 7 */
        cmpq    $2, %rcx
        jb      .Ldone

        movq    $1, %rdx                    /* i = 1 */
.Louter:
        cmpq    %rcx, %rdx
        jae     .Ldone
        movq    (%rsi, %rdx, 8), %rax       /* key = a[i] */
        movq    %rdx, %r8                   /* j = i */
.Linner:
        testq   %r8, %r8
        je      .Lstore
        movq    -8(%rsi, %r8, 8), %r9       /* a[j-1] */
        cmpq    %rax, %r9
        jle     .Lstore                     /* signed: stop when a[j-1] <= key */
        movq    %r9, (%rsi, %r8, 8)         /* a[j] = a[j-1] */
        decq    %r8
        jmp     .Linner
.Lstore:
        movq    %rax, (%rsi, %r8, 8)        /* a[j] = key */
        incq    %rdx
        jmp     .Louter

.Ldone:
        vzeroupper
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
