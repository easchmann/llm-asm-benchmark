/*
 * void prefix_sum(long n, const long *a, long *out);
 *
 * System V AMD64 ABI:
 *   rdi = n   (long, n >= 1)
 *   rsi = a   (const long *)
 *   rdx = out (long *)
 *
 * Computes:
 *   long s = 0;
 *   for (long i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * Implementation (AVX2, no AVX-512):
 *   - One ymm register holds 4 longs (4 x 64-bit lanes).
 *   - In-lane inclusive scan of [x0 x1] pairs:
 *         t = vpslldq(v,8); v = v + t
 *     (vpslldq shifts each 128-bit lane left by 8 bytes, i.e. [q0 q1] -> [0 q0])
 *   - Cross-lane step: after the pair scan v = [x0, x0+x1, x2, x2+x3].
 *     P = x0+x1 is broadcast with vpermq $0x55 and added, keeping the low
 *     lane untouched with vpblendd $0xF0:
 *         v = [x0, x0+x1, x2+P, x2+x3+P]   =   [x0, s1, s2, s3]  (inclusive scan)
 *   - The running total lives in %ymm7 in broadcast form [c c c c]; it is added
 *     to every vector and refreshed with vpermq $0xFF (broadcast the high qword),
 *     so after each vector %ymm7 = [S S S S] where S is the sum written so far.
 *   - Main loop: 16 longs per iteration, then a 4-long loop, then <= 3 scalars.
 *   - All loads/stores are unaligned (vmovdqu); no read goes past a[] / out[].
 *   - Adds wrap in two's complement exactly like the C code.
 *
 * (The previous version wrongly treated xmm as 4 lanes and advanced the
 *  pointers by element count instead of bytes; both are fixed here.)
 */

        .section .note.GNU-stack,"",@progbits

/* ------------------------------------------------------------------ */
/* scan_vec \v, \t1, \t2, \carry
 *   \v     : in = [x0 x1 x2 x3], out = inclusive prefix sums + \carry
 *   \t1,\t2: scratch
 *   \carry : in  = [c c c c]
 *            out = [S S S S], S = c + x0 + x1 + x2 + x3
 * ------------------------------------------------------------------ */
        .macro  scan_vec    v, t1, t2, carry
        vmovdqa  \v, \t1
        vpslldq  $8, \t1              /* [0, x0, 0, x2]                     */
        vpaddq   \t1, \v, \v          /* [x0, x0+x1, x2, x2+x3]             */
        vpermq   $0x55, \v, \t2       /* [P P P P], P = x0+x1               */
        vpaddq   \t2, \v, \t1         /* add P everywhere (temp)            */
        vpblendd $0xF0, \t1, \v, \v   /* low lane from \v, high from \t1    */
        vpaddq   \carry, \v, \v       /* add running total                  */
        vpermq   $0xFF, \v, \carry    /* broadcast last qword -> new total  */
        .endm

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 4
prefix_sum:
        vpxor   %ymm7, %ymm7, %ymm7   /* running total = 0 (broadcast)      */

        cmpq    $16, %rdi
        jb      .Ltry4

        .p2align 4
.L16loop:
        vmovdqu (%rsi), %ymm0         /* 16 longs                           */
        vmovdqu 32(%rsi), %ymm1
        vmovdqu 64(%rsi), %ymm2
        vmovdqu 96(%rsi), %ymm3

        scan_vec %ymm0, %ymm4, %ymm5, %ymm7
        scan_vec %ymm1, %ymm4, %ymm5, %ymm7
        scan_vec %ymm2, %ymm4, %ymm5, %ymm7
        scan_vec %ymm3, %ymm4, %ymm5, %ymm7

        vmovdqu %ymm0, (%rdx)         /* store results                      */
        vmovdqu %ymm1, 32(%rdx)
        vmovdqu %ymm2, 64(%rdx)
        vmovdqu %ymm3, 96(%rdx)

        addq    $128, %rsi            /* 16 longs = 128 bytes               */
        addq    $128, %rdx
        subq    $16, %rdi
        cmpq    $16, %rdi
        jae     .L16loop

        .p2align 4
.Ltry4:
        cmpq    $4, %rdi
        jb      .Lscalar

        .p2align 4
.L4loop:
        vmovdqu (%rsi), %ymm0         /* 4 longs = 32 bytes                 */
        scan_vec %ymm0, %ymm4, %ymm5, %ymm7
        vmovdqu %ymm0, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .L4loop

        .p2align 4
.Lscalar:
        testq   %rdi, %rdi            /* 0 .. 3 elements left               */
        jle     .Ldone
        vmovq   %xmm7, %rax           /* scalar running total               */

        .p2align 4
.Lsloop:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lsloop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum
